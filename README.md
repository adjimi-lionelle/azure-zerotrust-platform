# azure-zerotrust-platform

Infrastructure Azure entièrement décrite en **Terraform** pour héberger une application Symfony + React + MySQL selon une approche **Zero Trust** : aucune VM exposée sur Internet, aucun secret dans le code, accès basé sur les identités (Entra ID + RBAC).

**Auteure :** Lionelle ADJIMI ADAMOU — M2 Ingénierie des Réseaux et des Systèmes, UVSQ (Paris-Saclay)

**Technologies :** Terraform (azurerm 4.x) · Azure (VNet, NSG, ASG, VM Linux, Bastion, Network Watcher, ACR, AKS, Key Vault, Azure Policy) · MySQL · GitHub Actions · Helm

## En bref

- **0 IP publique sur les VM** : administration uniquement via Azure Bastion (HTTPS + authentification Entra ID).
- **Segmentation réseau** : 4 sous-réseaux, NSG par rôle, règles ciblant des Application Security Groups, Deny-All explicite.
- **Défense en profondeur** : MySQL n'accepte que le sous-réseau AKS, au niveau du NSG **et** au niveau de l'utilisateur MySQL.
- **Infrastructure as Code** : tout est recréable avec `terraform apply`, state distant sécurisé (sans clé d'accès).
- **Vérifié** : connexion via Bastion, blocage testé depuis la jumpbox, règles confirmées avec Network Watcher.

## Architecture

```
                         Internet
                            │ 80/443 (J3)
Toi ──HTTPS──► Azure Bastion│
              (seule IP     │
               publique)    ▼
VNet vnet-zt 10.0.0.0/16 — Spain Central
├── AzureBastionSubnet  10.0.4.0/26  → Azure Bastion (Basic, activable par session)
├── snet-admin          10.0.3.0/24  → vm-zt-jumpbox 10.0.3.10   NSG : 22 depuis Bastion → asg-jumpbox
├── snet-db             10.0.2.0/24  → vm-zt-db 10.0.2.10        NSG : 3306 depuis snet-aks, 22 depuis Bastion → asg-db
└── snet-aks            10.0.1.0/24  → AKS (J3)                  NSG : 80/443 depuis Internet
```

![Topologie](docs/topologie-j1.png)

## Choix de sécurité

| Mesure | Mise en œuvre |
|---|---|
| Pas d'exposition des VM | Aucune IP publique ; SSH uniquement via Azure Bastion |
| Authentification forte | Clé SSH dédiée au projet, mot de passe désactivé sur les VM |
| Segmentation | Un sous-réseau et un NSG par rôle ; Deny-All (4096) pour neutraliser `AllowVnetInBound` |
| Règles par rôle | Application Security Groups (`asg-db`, `asg-jumpbox`) plutôt que des IP |
| Base de données | MySQL écoute sur l'IP privée uniquement ; utilisateur `app@10.0.1.%`, droits limités à sa base |
| Identités | Identité managée (System-assigned) sur chaque VM, prête pour Key Vault (J6) |
| State Terraform | Azure Storage, clés d'accès désactivées, auth Entra ID + RBAC, versioning, verrou `CanNotDelete` |
| Secrets | Aucun dans le dépôt : `terraform.tfvars` exclu, mot de passe MySQL hors Git (Key Vault au J6) |

## Vérifications (J2)

| Test | Résultat |
|---|---|
| Connexion SSH via Bastion sur `vm-zt-db` | `10.0.2.10`, aucune IP publique |
| `nc -zv 10.0.2.10 3306` depuis la jumpbox | Bloqué (timeout) |
| Network Watcher – IP flow verify, jumpbox → MySQL | `Deny` – règle `Deny-All-Inbound` |
| Network Watcher – IP flow verify, snet-aks → MySQL | `Allow` – règle `Allow-MySQL-From-AKS` |
| Règles de sécurité effectives sur `nic-zt-db` | NSG du sous-réseau + règles par défaut |

![Connexion Bastion](docs/j2-bastion-ssh.png)
![Test NSG](docs/j2-nsg-test.png)

## Problèmes rencontrés et résolus

- **Série B indisponible en France Central** pour l'abonnement Azure for Students (`SkuNotAvailable`) → diagnostic avec `az vm list-skus`, migration vers **Spain Central** (région autorisée par la policy de l'abonnement) en recréant l'infra avec Terraform.
- **Manque de capacité ponctuel** (`AllocationFailed`) → taille définie **par VM** dans une table `locals` (`for_each`) : `Standard_B2ats_v2` (jumpbox), `Standard_B2ts_v2` (db).
- **Cohérence à terme de l'API** dans une région récente (faux 404, dérive du state) → resynchronisation du state, `-parallelism` réduit.
- **Provider figé en 3.0.0** → passage à `azurerm ~> 4.0`.

## Structure

```
infra/
├── main.tf          # provider + resource group
├── backend.tf       # state distant (Azure Storage)
├── variables.tf
├── outputs.tf       # IDs, IP privées des VM
├── network.tf       # VNet + sous-réseaux
├── security.tf      # NSG + ASG + associations
└── compute.tf       # NIC, VM (for_each), Azure Bastion (activable)
```

## Déploiement

Prérequis : Azure CLI, Terraform ≥ 1.6, un abonnement Azure, une clé SSH (`ssh-keygen -t rsa -b 4096 -f ~/.ssh/azure_zt`).

```bash
az login
cd infra
cp terraform.tfvars.example terraform.tfvars   # subscription_id, my_ip, location
terraform init
terraform apply                                # infra sans Bastion
terraform apply -var="bastion_enabled=true"    # avec Bastion, le temps d'une session
```

Fin de session (maîtrise des coûts) :

```bash
terraform apply                                # supprime Bastion
az vm deallocate -g rg-zt-lab -n vm-zt-jumpbox --no-wait
az vm deallocate -g rg-zt-lab -n vm-zt-db --no-wait
```

Suppression complète : `terraform destroy`

## Avancement

- [x] J1 : backend distant, VNet, sous-réseaux, NSG, ASG
- [x] J2 : VM sans IP publique, Azure Bastion, MySQL, tests Network Watcher
- [ ] J3 : Azure Container Registry + AKS
- [ ] J4 : déploiement de l'application avec Helm
- [ ] J5 : CI/CD GitHub Actions (OIDC, sans secret)
- [ ] J6 : gestion des accès (RBAC, identités managées, Key Vault, Workload Identity)
- [ ] J7 : Azure Policy, budget, audit KQL
