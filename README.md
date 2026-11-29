# azure-zerotrust-platform

## Auteur

Lionelle ADJIMI ADAMOU — M2 Ingénierie des Réseaux et des Systèmes, UVSQ (Paris-Saclay)

## description du projet

Déploiement d'une application Symfony + React + MySQL sur Microsoft Azure avec Terraform, sécurisé selon une approche **Zero Trust** : aucune VM exposée sur Internet, aucun secret dans le code, accès basé sur les identités (Entra ID + RBAC).

**Technologies :** Terraform · Azure (VNet, NSG, ASG, VM, Bastion, ACR, AKS, Key Vault, Azure Policy) · GitHub Actions · Helm

## Architecture réseau

```
VNet vnet-zt 10.0.0.0/16
├── snet-aks            10.0.1.0/24  → AKS        NSG : 80/443 depuis Internet
├── snet-db             10.0.2.0/24  → VM MySQL   NSG : 3306 depuis snet-aks, 22 depuis Bastion
├── snet-admin          10.0.3.0/24  → Jumpbox    NSG : 22 depuis Bastion
└── AzureBastionSubnet  10.0.4.0/26  → Azure Bastion
```

![Topologie](docs/topologie-j1.png)

## Choix de sécurité

- **Aucune IP publique sur les VM** : accès SSH uniquement via Azure Bastion.
- **Segmentation** : un sous-réseau et un NSG par rôle, et une règle Deny-All (priorité 4096) pour neutraliser la règle par défaut `AllowVnetInBound`.
- **Application Security Groups** : les règles ciblent des rôles (`asg-db`, `asg-jumpbox`) plutôt que des adresses IP.
- **State Terraform protégé** : stocké dans Azure Storage avec les clés d'accès désactivées, une authentification Entra ID + RBAC (`Storage Blob Data Contributor`), le versioning et un verrou `CanNotDelete`.

## Structure

```
infra/
├── main.tf          # provider + resource group
├── backend.tf       # state distant (Azure Storage)
├── variables.tf
├── outputs.tf
├── network.tf       # VNet + sous-réseaux
└── security.tf      # NSG + ASG + associations
```

## Déploiement

Prérequis : Azure CLI, Terraform ≥ 1.6, un abonnement Azure.

```bash
az login
cd infra
cp terraform.tfvars.example terraform.tfvars   # renseigner subscription_id, my_ip, location
terraform init
terraform plan
terraform apply
```

Suppression : `terraform destroy`

## Avancement

- [x] J1 : backend distant, VNet, sous-réseaux, NSG, ASG
- [ ] J2 : VM jumpbox + VM MySQL, Azure Bastion, tests Network Watcher
- [ ] J3 : Azure Container Registry + AKS
- [ ] J4 : déploiement de l'application avec Helm
- [ ] J5 : CI/CD GitHub Actions (OIDC, sans secret)
- [ ] J6 : gestion des accès (RBAC, identités managées, Key Vault, Workload Identity)
- [ ] J7 : Azure Policy, budget, audit KQL
