# Terraform: hands-on, step by step

Terraform compares three things: code, state and reality. `plan` shows the difference. `apply` removes it.

| Term | Meaning |
|---|---|
| provider | a plugin that talks to an API (Azure, Databricks, Kubernetes) |
| resource | an object that Terraform manages |
| state | Terraform's memory: which objects it created |
| drift | someone changed reality outside the code |

## Part 1. Without a cloud

Terraform creates two text files. Open `00-basics/main.tf` and read it.

```bash
cd terraform/00-basics
terraform init
terraform plan
```

Expect: `Plan: 3 to add, 0 to change, 0 to destroy.`

```bash
terraform apply
cat out/api.txt
terraform plan
```

Type `yes`. The second `plan` shows `No changes`. This is idempotency: running it again changes nothing.

### State

```bash
terraform state list
terraform state show 'local_file.config["api"]'
```

State also stores secrets in plain text. That is why it is not in git. A team keeps it in Azure Storage with locking.

### Drift

```bash
echo broken > out/api.txt
terraform plan
terraform apply
cat out/api.txt
```

Terraform sees the outside edit and restores the file to match the code. `plan` shows `Plan: 1 to add`.

### Replace: the most dangerous part

```bash
terraform plan -var team=shop
```

Expect: `must be replaced`, `forces replacement`, `Plan: 2 to add, 0 to change, 2 to destroy.`
For a file this is safe. For a database it means data loss. Always search the plan for the word `replaced`.

### for_each

```bash
terraform plan -var 'services=["api","worker","relay"]'
```

Expect: `Plan: 1 to add`. The existing files do not change.

```bash
terraform destroy
```

## Part 2. Cluster

Read `01-cluster/main.tf`. It creates one control plane and two workers. Port 8080 on your Mac leads to port 30080 in the cluster.

```bash
cd ../01-cluster
terraform plan
terraform output
```

Expect: `No changes` and `context = "kind-k8s-lab"`.

## Part 3. Platform

Read these files in `02-platform`: `namespaces.tf`, `credentials.tf`, `helm.tf`.

Create drift in the live cluster:

```bash
cd ../02-platform
kubectl --context kind-k8s-lab label ns lessons managed-by=me --overwrite
terraform plan
terraform apply
```

Expect: `"managed-by" = "me" -> "terraform"` and `Plan: 0 to add, 1 to change, 0 to destroy.`

## Questions for yourself

1. Why are the cluster and the platform in different folders?
2. What happens if you delete the state file and run `apply`?
3. How is Terraform `apply` like `kubectl apply`, and how is it different?

<details><summary>Answers</summary>

1. They have different lifecycles. The `kubernetes` provider needs a ready cluster. A mistake in the platform does not touch the cluster.
2. Terraform forgets its objects and wants to create them again. You get an `already exists` error.
3. Both compare the desired state with the actual state. Terraform does it only when you run it. Kubernetes does it all the time.

</details>
