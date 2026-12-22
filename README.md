# Lab: fix a multi-AZ AWS foundation

[![ci](https://github.com/mustaphahaadi/aws-multi-az-foundation-lab/actions/workflows/ci.yml/badge.svg)](https://github.com/mustaphahaadi/aws-multi-az-foundation-lab/actions/workflows/ci.yml)

The badge is red on purpose. Your job is to turn it green.

## The scenario

A colleague wrote this Terraform for a three-tier web stack on AWS: a VPC, a
load balancer, a containerised app on ECS Fargate and PostgreSQL on RDS. It
deploys and the app answers requests. Then it went to architecture review, and
the reviewer sent it back with ten findings across four areas.

Fix all ten. You do not need an AWS account: the checker runs the
configuration against a mocked provider.

```
make verify
```

It ends with a line like `Failure! 4 passed, 9 failed.` When it reads
`Success! 13 passed, 0 failed.` you are done. Each failing check prints one
sentence saying what the reviewer expects.

## Setup

1. Fork this repository and clone your fork.
2. Install [Terraform](https://developer.hashicorp.com/terraform/install) 1.10
   or newer (or OpenTofu, then use `make verify TF=tofu`) and GNU Make.
3. Run `make verify` and read the failures.

GitHub Actions runs the same command on every push, so your fork's badge shows
your progress.

## Tasks

Work in order. Change only the files named in each task, and do not edit
anything under `infra/tests/`.

### Task 1: network (2 findings)

File: `infra/modules/network/main.tf`

> "The database subnets can reach the internet. And I set
> `single_nat_gateway = false` for the high-availability environment but still
> got one NAT gateway, so losing that AZ cuts off every other AZ's outbound
> traffic."

<details><summary>Hint</summary>

A subnet is isolated when its route table has no route beyond the VPC's own
local one. For the NAT gateways, look at how `nat_count` is computed and at
which gateway each app route table points to.

</details>

### Task 2: security groups (2 findings)

File: `infra/security.tf`

> "Anything launched anywhere in this VPC can open a connection to the
> database. And the app tasks can send any traffic to any address on any port."

<details><summary>Hint</summary>

A security group rule can name another security group as its source in place
of a CIDR range. For egress, list what the tasks actually need to reach: the
database, and AWS APIs over HTTPS.

</details>

### Task 3: database (4 findings)

File: `infra/modules/database/main.tf`

> "Data is unencrypted at rest. Clients may connect without TLS. There are no
> backups. And the `ha` environment asks for Multi-AZ but does not get it."

<details><summary>Hint</summary>

Three of these are single arguments on `aws_db_instance`, and two of those
should take their value from a variable the module already declares. The
fourth is a database parameter.

</details>

### Task 4: compute (2 findings)

File: `infra/modules/ecs_service/main.tf`

> "The execution role can read every secret in the account. And when a
> deployment ships a broken image, the service just keeps trying it."

<details><summary>Hint</summary>

The module already receives the list of secrets it is allowed to read. For
deployments, ECS has a circuit breaker that can roll back by itself.

</details>

## Checking your work for real (optional, costs money)

With an AWS account you can deploy your fixed stack and run the live checks:

```
make up      # about 15 minutes; roughly $0.13 per hour while it runs
make down    # always run this when you finish
```

`make up` ends by checking the running stack: the load balancer answers, tasks
reach the database, tasks run in at least two Availability Zones, and nothing
has a public IP.

## Solution

The `solution` branch fixes one task per commit, and each commit message
explains why the change matters. Try every task before you look.

```
git log --oneline main..origin/solution
git diff main origin/solution -- infra/
```

The complete project, with its architecture diagram, cost breakdown and design
trade-offs, is
[aws-multi-az-foundation](https://github.com/mustaphahaadi/aws-multi-az-foundation).
