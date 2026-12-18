"""Shreevexa capacity bot: creates ONE Always Free server in Mumbai when Oracle has room.
Runs from GitHub Actions. Only Always Free shapes are ever requested."""
import base64, json, os, re, sys, time
import oci

b = json.loads(base64.b64decode(re.sub(r"\s", "", os.environ["OCI_BUNDLE"])))
cfg = {"user": b["user"], "fingerprint": b["fingerprint"], "tenancy": b["tenancy"],
       "region": b["region"], "key_content": b["key"]}
T = b["tenancy"]
compute = oci.core.ComputeClient(cfg)
net = oci.core.VirtualNetworkClient(cfg)
idn = oci.identity.IdentityClient(cfg)
NAME = "shreevexa-web"
TRIES = [("VM.Standard.A1.Flex", 2), ("VM.Standard.A1.Flex", 1), ("VM.Standard.E2.1.Micro", None)]


def log(*a):
    print(time.strftime("%H:%M:%S"), *a, flush=True)


def existing():
    for i in oci.pagination.list_call_get_all_results(compute.list_instances, T).data:
        if i.lifecycle_state not in ("TERMINATED", "TERMINATING"):
            return i
    return None


def subnet_id():
    s = net.list_subnets(T, display_name="shreevexa-public-subnet").data
    return s[0].id


def reserved_ip():
    ips = net.list_public_ips("REGION", T, lifetime="RESERVED").data
    return next(p for p in ips if p.display_name == "shreevexa-ip")


def image_for(shape):
    imgs = compute.list_images(T, operating_system="Canonical Ubuntu", operating_system_version="24.04",
                               shape=shape, sort_by="TIMECREATED", sort_order="DESC").data
    return next(i.id for i in imgs if "Minimal" not in i.display_name)


def attach_ip(inst):
    inst = oci.wait_until(compute, compute.get_instance(inst.id), "lifecycle_state", "RUNNING",
                          max_wait_seconds=900).data
    ip = reserved_ip()
    vnic_att = compute.list_vnic_attachments(T, instance_id=inst.id).data[0]
    priv = net.list_private_ips(vnic_id=vnic_att.vnic_id).data[0]
    if ip.private_ip_id != priv.id:
        net.update_public_ip(ip.id, oci.core.models.UpdatePublicIpDetails(private_ip_id=priv.id))
    log("READY", ip.ip_address, inst.shape)
    return True


def capacity(ad):
    """Asks Oracle which free sizes have room. Not a launch, so it doesn't hit the launch rate limit."""
    M = oci.core.models
    sa = [M.CreateCapacityReportShapeAvailabilityDetails(
              instance_shape=shape,
              instance_shape_config=M.CapacityReportInstanceShapeConfig(ocpus=cpus, memory_in_gbs=4) if cpus else None)
          for shape, cpus in TRIES]
    try:
        r = compute.create_compute_capacity_report(M.CreateComputeCapacityReportDetails(
            compartment_id=T, availability_domain=ad, shape_availabilities=sa)).data
        return [a.availability_status for a in r.shape_availabilities]
    except oci.exceptions.ServiceError as e:
        log("capacity report unavailable:", e.status, e.message)
        return None


def launch_one(ad, sn, ud, shape, cpus):
    d = oci.core.models.LaunchInstanceDetails(
        compartment_id=T, availability_domain=ad, display_name=NAME, shape=shape,
        source_details=oci.core.models.InstanceSourceViaImageDetails(
            image_id=image_for(shape), boot_volume_size_in_gbs=50),
        create_vnic_details=oci.core.models.CreateVnicDetails(
            subnet_id=sn, assign_public_ip=False, hostname_label="web"),
        metadata={"ssh_authorized_keys": b["ssh_pub"].strip(), "user_data": ud},
        instance_options=oci.core.models.InstanceOptions(are_legacy_imds_endpoints_disabled=True))
    if cpus:
        d.shape_config = oci.core.models.LaunchInstanceShapeConfigDetails(ocpus=cpus, memory_in_gbs=4)
    try:
        inst = compute.launch_instance(d, retry_strategy=oci.retry.NoneRetryStrategy()).data
        log("LAUNCHED", shape, cpus)
        return inst
    except oci.exceptions.ServiceError as e:
        log("launch failed:", shape, cpus or "", "-", e.message)
        return None


AD = idn.list_availability_domains(T).data[0].name
SN = subnet_id()
UD = base64.b64encode(open(os.path.join(os.path.dirname(__file__), "user-data.sh"), "rb").read()).decode()
rnd = 0


def launch():
    """One round: at most ONE launch request, so Oracle's per-tenant rate limit isn't hit."""
    global rnd
    rnd += 1
    st = capacity(AD)
    if st is not None:
        log("capacity:", ", ".join(f"{s}{'-' + str(c) if c else ''}={x}" for (s, c), x in zip(TRIES, st)))
        for (shape, cpus), x in zip(TRIES, st):
            if x == "AVAILABLE":
                return launch_one(AD, SN, UD, shape, cpus)
        if rnd % 10:  # report can lag; every 10th round try a launch anyway
            return None
    shape, cpus = TRIES[(rnd // 10) % len(TRIES)] if st is not None else TRIES[rnd % len(TRIES)]
    return launch_one(AD, SN, UD, shape, cpus)


# Keep trying every minute for LOOP_MINUTES, so checks don't depend on GitHub's cron timing.
deadline = time.time() + 60 * float(os.environ.get("LOOP_MINUTES", "0"))
while True:
    inst = existing() or launch()
    if inst is not None:
        break
    if time.time() > deadline:
        sys.exit(0)  # next scheduled run continues
    time.sleep(60)
attach_ip(inst)
open(os.environ.get("GITHUB_OUTPUT", "/dev/null"), "a").write("done=true\n")
