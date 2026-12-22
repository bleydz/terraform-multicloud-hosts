# terraform-multicloud-hosts

[![CI](https://github.com/bleydz/terraform-multicloud-hosts/actions/workflows/ci.yml/badge.svg)](https://github.com/bleydz/terraform-multicloud-hosts/actions/workflows/ci.yml)

Creates the same three hosts, two web and one load balancer, on Docker, AWS, GCP or Azure. You can build and test for free on your own machine, then add `TARGET=aws`, `TARGET=gcp` or `TARGET=azure` to the same commands and get the same Ansible inventory back.

> **What has been tested:** the Docker target is built, checked and destroyed for real by `make e2e`. The cloud targets are validated and tested with mocked providers. They have not been applied to a live account.

[Quick start](#quick-start) · [How it works](#how-it-works) · [AWS](#aws) · [GCP](#gcp) · [Azure](#azure) · [Back to Docker](#going-back-to-docker) · [Testing](#testing) · [Limits](#limits-and-what-is-left-out)

## What it does

```
                    hosts = { web1, web2, lb1 }      same inputs
                                 │
        ┌───────────────┬────────┴──────┬───────────────┐
 targets/docker    targets/aws     targets/gcp    targets/azure
  containers        EC2 + VPC      Compute + VPC     VMs + VNet
        └───────────────┴────────┬──────┴───────────────┘
                        modules/inventory
                                 │
                      build/inventory.yml            same output
```

It creates bare Ubuntu 24.04 hosts with SSH, and nothing else. Installing software is a job for a configuration tool, so the output is an Ansible inventory:

- [ansible-web-stack](https://github.com/bleydz/ansible-web-stack) uses it to deploy a load-balanced web service.
- [fleetcheck](https://github.com/bleydz/fleetcheck) uses it to check that the service is up.

Neither is needed to use this repo.

## Requirements

- Linux, or Windows with WSL 2
- Terraform 1.9 or later, `make`, `ssh`
- Docker, for the default target
- For `make e2e`: ansible-core. For `make lint`: tflint and shellcheck

On Windows, clone inside the WSL filesystem (`~/`), not `/mnt/c`. File permissions are lost there, and SSH refuses a private key that others can read.

## Quick start

```bash
git clone https://github.com/bleydz/terraform-multicloud-hosts.git
cd terraform-multicloud-hosts
make up               # build three hosts in Docker, write build/inventory.yml
make ssh HOST=web1    # log in to one
make down             # destroy them
```

`make` on its own lists every command.

## Example output

From `make up` (IDs shortened, plan omitted):

```
docker_network.this: Creating...
docker_image.host: Creating...
docker_image.host: Creation complete after 1s
docker_network.this: Creation complete after 2s
docker_container.host["web2"]: Creating...
docker_container.host["web1"]: Creating...
docker_container.host["lb1"]: Creating...
docker_container.host["web2"]: Creation complete after 4s
docker_container.host["lb1"]: Creation complete after 4s
docker_container.host["web1"]: Creation complete after 4s

Apply complete! Resources: 5 added, 0 changed, 0 destroyed.
wrote build/inventory.yml for docker; service URL will be http://127.0.0.1:8080
```

The image was already in the build cache for that run. The first build also downloads packages, so it takes longer.

`build/inventory.yml`:

```yaml
"all":
  "children":
    "lb":
      "hosts":
        "lb1":
          "ansible_host": "127.0.0.1"
          "ansible_port": 2221
          "ansible_user": "ops"
          "private_address": "172.18.0.4"
          "service_url": "http://127.0.0.1:8080"
    "web":
      "hosts":
        "web1":
          "ansible_host": "127.0.0.1"
          "ansible_port": 2222
          "ansible_user": "ops"
          "private_address": "172.18.0.3"
        "web2":
          "ansible_host": "127.0.0.1"
          "ansible_port": 2223
          "ansible_user": "ops"
          "private_address": "172.18.0.2"
```

## How it works

**One Terraform root per target.** The alternative is a single root with a `target` variable. That would make a Docker user download the AWS, Google and Azure providers (over 1 GB unpacked), configure three clouds they have no login for, and keep everything in one state file. Separate roots keep downloads, credentials and state apart.

**The targets cannot drift.** `variables.tf` and `outputs.tf` are the same file in all four directories, and `scripts/check-contract.sh` fails CI if a copy differs. Settings that only one cloud has are in that target's `cloud.tf`.

| Shared input | Default | Meaning |
|---|---|---|
| `name` | `demo` | Name prefix, and the `project` tag on cloud hosts |
| `hosts` | `web1`, `web2`, `lb1` | Map of host name to role. Roles are `web` and `lb`, with exactly one `lb` |
| `ssh_public_key_path` | `.keys/id_ed25519.pub` | Key installed on every host. `make keys` creates it |

**The inventory contract.** This is all that the other repos rely on:

- groups `web` and `lb`
- `ansible_host`, `ansible_port`, `ansible_user`: how you reach the host
- `private_address`: how the other hosts reach it
- `service_url`, on `lb` hosts only: where the service will answer

The private key is not in the inventory. It is in `.keys/id_ed25519`, which git ignores.

**Docker hosts act like small VMs.** They run systemd and sshd, so a playbook that starts a service works the same as on a real machine. systemd needs the containers to be privileged. That is acceptable on your own machine for a lab and is not a production pattern. Ports are published on `127.0.0.1` only. SSH ports are given out in name order from 2221, so adding a host can move the ones that sort after it.

**Cloud network rules** are the same everywhere: SSH to every host and HTTP to the load balancer, both only from `allowed_cidr`. That setting has no default, and `0.0.0.0/0` is refused.

## All three repos together

With [ansible-web-stack](https://github.com/bleydz/ansible-web-stack) and [fleetcheck](https://github.com/bleydz/fleetcheck) cloned beside this repo, the inventory carries the hosts all the way to a checked service. This is a real run on the Docker target, showing only the last lines of the first two commands:

```
$ make up
wrote build/inventory.yml for docker; service URL will be http://127.0.0.1:8080

$ cd ../ansible-web-stack
$ make deploy INVENTORY=../terraform-multicloud-hosts/build/inventory.yml \
              KEY=../terraform-multicloud-hosts/.keys/id_ed25519
    msg: http://127.0.0.1:8080 serves 1.1.0 from web1, web2

$ cd ../fleetcheck
$ fleetcheck -i ../terraform-multicloud-hosts/build/inventory.yml -c examples/checks.yml --wait 60
RESULT  CHECK  HOST  TARGET                         TIME   DETAIL
ok      ssh    lb1   127.0.0.1:2221                 2 ms   connected
ok      ssh    web1  127.0.0.1:2222                 4 ms   connected
ok      ssh    web2  127.0.0.1:2223                 4 ms   connected
ok      site   lb1   http://127.0.0.1:8080/healthz  14 ms  status 200

4 of 4 checks passed
```

The commands are the same after `make up TARGET=aws`, `gcp` or `azure`, because the inventory has the same shape.

A separate lab, [ztp-lab](https://github.com/bleydz/ztp-lab), covers zero-touch provisioning of network devices.

## Switching to a cloud

The steps are the same for each cloud: log in, fill in `targets/<cloud>/terraform.tfvars`, and add `TARGET=<cloud>` to the commands you already know.

| | Docker | AWS | GCP | Azure |
|---|---|---|---|---|
| You must set | nothing | `allowed_cidr` | `allowed_cidr`, `project_id` | `allowed_cidr` |
| Default place | your machine | `eu-west-2` | `europe-west2-a` | `uksouth` |
| Default size | - | `t3.micro` | `e2-micro` | `Standard_B2ats_v2` |
| SSH user | `ops` | `ubuntu` | `ops` | `ops` |

Cloud hosts cost money while they exist. `up` and `down` show the plan and wait for you to type `yes`; run `make down TARGET=...` when you finish.

To avoid typing `TARGET` each time, run `export TARGET=aws`. To make another cloud the permanent default, change `TARGET ?= docker` at the top of the Makefile.

### AWS

You need an AWS account and the [AWS CLI](https://docs.aws.amazon.com/cli/latest/userguide/getting-started-install.html). The login must be able to manage EC2 and VPC, and to read public SSM parameters (`ssm:GetParameter`), which is where the Ubuntu image ID comes from.

```bash
# 1. Log in, one of these
aws configure sso          # first time with IAM Identity Center; later: aws sso login
aws configure              # or with an access key

# If you used a named profile
export AWS_PROFILE=my-profile

# Check which account you are about to use
aws sts get-caller-identity

# 2. Settings
cp targets/aws/terraform.tfvars.example targets/aws/terraform.tfvars
curl -4 https://checkip.amazonaws.com     # your public address
"${EDITOR:-nano}" targets/aws/terraform.tfvars
#    allowed_cidr = "<your address>/32"

# 3. Review, create, log in
make plan TARGET=aws
make up   TARGET=aws
make ssh  HOST=web1

# 4. Destroy
make down TARGET=aws
```

It creates a VPC with one public subnet, a security group per role, a key pair, and three EC2 instances with encrypted disks and IMDSv2 required.

Optional settings: `region`, `instance_type` (x86_64 only), `name`, `hosts`.

### GCP

You need an existing project with billing enabled, and the [gcloud CLI](https://cloud.google.com/sdk/docs/install). The login needs `roles/compute.admin` on the project. Turning on the API also needs `roles/serviceusage.serviceUsageAdmin`; a project owner has both.

```bash
# 1. Log in to gcloud itself and pick the project
gcloud auth login
gcloud projects list
gcloud config set project my-project-id

# Turn on the Compute Engine API (once per project)
gcloud services enable compute.googleapis.com

# A second login, which is the one Terraform uses
gcloud auth application-default login

# 2. Settings
cp targets/gcp/terraform.tfvars.example targets/gcp/terraform.tfvars
curl -4 https://checkip.amazonaws.com     # your public address
"${EDITOR:-nano}" targets/gcp/terraform.tfvars
#    project_id   = "my-project-id"
#    allowed_cidr = "<your address>/32"

# 3. Review, create, log in
make plan TARGET=gcp
make up   TARGET=gcp
make ssh  HOST=web1

# 4. Destroy
make down TARGET=gcp
```

It creates a VPC network with one subnet, three firewall rules that match on network tags, and three Compute Engine instances.

Optional settings: `region` and `zone` (change both together), `instance_type` (x86_64 only), `name`, `hosts`.

This target turns OS Login off on its instances, because OS Login ignores the key in instance metadata. It will not work in an organisation that enforces OS Login.

### Azure

You need a subscription and the [Azure CLI](https://learn.microsoft.com/cli/azure/install-azure-cli). The login needs the Contributor role on the subscription.

```bash
# 1. Log in and choose the subscription. The export pins it for this shell; without it, Terraform
#    uses whichever subscription the Azure CLI has selected at the time
az login
az account set --subscription "My subscription"
export ARM_SUBSCRIPTION_ID=$(az account show --query id --output tsv)

# Once per subscription. Version 5 of the azurerm provider no longer does this for you
az provider register --namespace Microsoft.Compute --wait
az provider register --namespace Microsoft.Network --wait

# 2. Settings
cp targets/azure/terraform.tfvars.example targets/azure/terraform.tfvars
curl -4 https://checkip.amazonaws.com     # your public address
"${EDITOR:-nano}" targets/azure/terraform.tfvars
#    allowed_cidr = "<your address>/32"

# 3. Review, create, log in
make plan TARGET=azure
make up   TARGET=azure
make ssh  HOST=web1

# 4. Destroy, with the same subscription selected
make down TARGET=azure
```

It creates a resource group, a virtual network with one subnet, a network security group per role, and three VMs with static public addresses.

Optional settings: `location`, `instance_type` (x86_64 only), `name`, `hosts`. A subscription may have no quota for a size, or a region may not offer it. If the apply says so, set another `instance_type` or `location`.

### Going back to Docker

```bash
make down TARGET=aws    # or gcp, azure
unset TARGET            # if you exported it
make up
```

Each target has its own state, so more than one can be up at once. `build/` holds the inventory of whichever you ran last; `make inventory TARGET=aws` rewrites it. `make down` deletes `build/`.

### Keeping state in the cloud

State is a local file by default, which is fine for one person. To share it, create a bucket or container and add `backend.tf` to the target:

```hcl
# targets/aws/backend.tf (use_lockfile needs Terraform 1.10 or later)
terraform {
  backend "s3" {
    bucket       = "my-terraform-state"
    key          = "demo/terraform.tfstate"
    region       = "eu-west-2"
    use_lockfile = true
  }
}

# targets/gcp/backend.tf
terraform {
  backend "gcs" {
    bucket = "my-terraform-state"
    prefix = "demo"
  }
}

# targets/azure/backend.tf
terraform {
  backend "azurerm" {
    resource_group_name  = "terraform-state"
    storage_account_name = "mytfstate"
    container_name       = "tfstate"
    key                  = "demo.tfstate"
    use_azuread_auth     = true
  }
}
```

For Azure, `use_azuread_auth` means the login also needs the Storage Blob Data Contributor role on that container.

If the target already has local state, move it with `terraform -chdir=targets/<target> init -migrate-state`.

## Testing

```bash
make test    # every target, with mocked providers: no credentials, nothing created
make e2e     # the Docker target for real
make lint    # formatting, the shared-file check, tflint, shellcheck
```

`make test` downloads all four providers. It checks the inventory each target produces, that SSH is only open to `allowed_cidr`, that web hosts take HTTP only through the load balancer (AWS and GCP), and that bad input is refused. A mocked provider cannot show that a cloud would accept the configuration, that an instance size is available, or that a login has the right permissions.

`make e2e` creates the Docker hosts, checks that a second plan finds nothing to change, logs in to each host, and destroys them.

CI runs all three, with the mocked tests on both Terraform 1.9.8 and 1.17.3.

## Limits and what is left out

- Every cloud host has a public address, protected by the firewall rules. Production would use private subnets with a bastion or VPN.
- The load balancer is a host you configure, not a managed one such as ALB. That keeps the shape the same on all four targets.
- On Azure, web hosts accept traffic from the whole virtual network, which is Azure's default rule, rather than from the load balancer alone.
- All Docker hosts share SSH host keys, because the keys are made when the image is built.
- No autoscaling, DNS, TLS or Kubernetes.

## Licence

[MIT](LICENSE)
