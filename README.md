# azure-zerotrust-platform

Infrastructure Azure décrite en **Terraform** pour héberger une application **Symfony + React + MySQL** sur **AKS** selon une approche **Zero Trust** : aucune VM exposée sur Internet, aucun secret dans le code ni dans la CI/CD, accès fondé sur les identités (Entra ID + Azure RBAC) avec le moindre privilège.

🌐 **Application en ligne :** https://passresto.cm (disponible pendant les sessions de lab : l'infrastructure est arrêtée le reste du temps pour maîtriser les coûts)

**Auteure :** Lionelle ADJIMI ADAMOU — M2 Ingénierie des Réseaux et des Systèmes, UVSQ (Paris-Saclay) · projet personnel de préparation à l'AZ-104

**Technologies :** Terraform (azurerm 4.x) · Azure (VNet, NSG, ASG, VM Linux, Bastion, Network Watcher, ACR, AKS, Azure DNS, Key Vault, Private Endpoint, identités managées, Entra ID) · Kubernetes · Gateway API (Istio) · Workload Identity · Secrets Store CSI · cert-manager / Let's Encrypt · Docker · GitHub Actions (OIDC) · MySQL

## En bref

- **0 IP publique sur les VM** : administration uniquement via Azure Bastion (activé le temps d'une session).
- **Segmentation réseau** : 4 sous-réseaux, un NSG par rôle, règles ciblant des Application Security Groups, Deny-All explicite.
- **Défense en profondeur** : MySQL n'accepte que le sous-réseau AKS, au niveau du NSG **et** au niveau de l'utilisateur MySQL.
- **AKS intégré à Entra ID** : authentification Entra ID, autorisations Azure RBAC jusque dans les namespaces, API restreinte par IP.
- **ACR privé** : compte administrateur désactivé, images tirées par identité managée (AcrPull).
- **HTTPS** : certificats Let's Encrypt émis et renouvelés automatiquement par cert-manager, redirection HTTP → HTTPS.
- **CI/CD sans secret** : GitHub Actions s'authentifie par fédération OIDC ; droits limités à l'ACR et au namespace applicatif.
- **Secrets sans mot de passe** : Key Vault (RBAC) joignable par point de terminaison privé ; le backend lit ses secrets via Workload Identity, aucun secret n'est créé à la main dans le cluster.
- **Accès humains gouvernés** : utilisateurs dans des groupes, rôle personnalisé « VM Operator », comptes locaux AKS désactivés, revue des accès documentée.
- **Infrastructure as Code** : tout est recréable avec `terraform apply`, state distant sécurisé (sans clé d'accès).

## Architecture

```
  Utilisateur ──HTTPS──► passresto.cm (Azure DNS)
                                │ 443 (80 → redirection 301)
                                ▼
VNet vnet-zt 10.0.0.0/16 — Spain Central
├── snet-aks            10.0.1.0/24  → AKS aks-zt (2 nœuds, Azure CNI Overlay)
│                                      Gateway API (Istio) → ibai-frontend / ibai-backend
│                                      NSG : 80/443 depuis Internet
├── snet-db             10.0.2.0/24  → vm-zt-db 10.0.2.10 (MySQL)
│                                      NSG : 3306 depuis snet-aks, 22 depuis Bastion → asg-db
├── snet-admin          10.0.3.0/24  → vm-zt-jumpbox 10.0.3.10
│                                      NSG : 22 depuis Bastion → asg-jumpbox
├── AzureBastionSubnet  10.0.4.0/26  → Azure Bastion (Basic, activable par session)
└── snet-pe             10.0.5.0/24  → point de terminaison privé du Key Vault (10.0.5.4)

  Admin ──HTTPS + Entra ID──► Azure Bastion ──SSH──► VM (aucune IP publique)

  GitHub Actions ──OIDC──► Entra ID ──► identité id-zt-github
        ├── AcrPush ───────────────► acrztcuofro (ACR privé)
        └── az aks command invoke ─► aks-zt, namespace ibai uniquement
                                       ▲
                     AKS tire les images par identité managée (AcrPull)

  Pod ibai-backend ──OIDC (ServiceAccount)──► Entra ID ──► identité id-zt-ibai-backend
        └── Key Vault Secrets User ──► kv-zt-cuofro via 10.0.5.4 (réseau privé)
```

![Topologie](docs/topologie-j1.png)

## Choix de sécurité

| Mesure | Mise en œuvre |
|---|---|
| Pas d'exposition des VM | Aucune IP publique ; SSH uniquement via Azure Bastion |
| Authentification forte | Clé SSH dédiée au projet, mot de passe désactivé sur les VM |
| Segmentation | Un sous-réseau et un NSG par rôle ; Deny-All (4096) pour neutraliser `AllowVnetInBound` |
| Règles par rôle | Application Security Groups (`asg-db`, `asg-jumpbox`) plutôt que des IP |
| Base de données | MySQL écoute sur l'IP privée uniquement ; utilisateur `ibai@10.0.1.%`, droits limités à sa base |
| Accès au cluster | Entra ID + Azure RBAC pour Kubernetes ; API server limitée à l'IP de l'administratrice ; `kubelogin` |
| Registre d'images | ACR Basic, compte admin désactivé ; AKS tire les images avec son identité kubelet (rôle AcrPull) |
| Exposition de l'application | Gateway API (module Istio d'AKS) ; seul point d'entrée public du cluster |
| Chiffrement en transit | HTTPS Let's Encrypt via cert-manager (défi HTTP-01 sur la Gateway), redirection 301 |
| CI/CD | Fédération OIDC GitHub → Entra ID : aucun secret stocké dans GitHub. Le *subject* inclut les ID immuables du dépôt et la branche `main` |
| Moindre privilège du pipeline | `AcrPush` sur l'ACR ; **rôle personnalisé** limité à `az aks command invoke` (ne permet ni d'arrêter ni de supprimer le cluster) ; `AKS RBAC Writer` sur le seul namespace `ibai` |
| State Terraform | Azure Storage, clés d'accès désactivées, auth Entra ID + RBAC, versioning, verrou `CanNotDelete` |
| Secrets | Aucun dans les dépôts ni dans le state Terraform. Key Vault en RBAC, pare-feu (IP d'administration) + point de terminaison privé et zone DNS privée ; le pod backend y accède via **Workload Identity** (fédération OIDC du ServiceAccount) et le driver CSI, avec rotation automatique |
| Accès humains | Rôles attribués à des **groupes** Entra ID (dev, ops, audit) ; rôle personnalisé **VM Operator** (démarrer/arrêter sans créer ni supprimer) ; **comptes locaux AKS désactivés** (accès 100 % Entra ID) |

## Vérifications

### Réseau et VM

| Test | Résultat |
|---|---|
| Connexion SSH via Bastion sur `vm-zt-db` | `10.0.2.10`, aucune IP publique |
| `nc -zv 10.0.2.10 3306` depuis la jumpbox | Bloqué (timeout) |
| Network Watcher – IP flow verify, jumpbox → MySQL | `Deny` – règle `Deny-All-Inbound` |
| Network Watcher – IP flow verify, snet-aks → MySQL | `Allow` – règle `Allow-MySQL-From-AKS` |
| Règles de sécurité effectives sur `nic-zt-db` | NSG du sous-réseau + règles par défaut |

![Test NSG](docs/nsg-test.png)

### ACR et AKS

| Test | Résultat |
|---|---|
| `az acr login` puis `docker push` | Push accepté via Entra ID (compte admin désactivé) |
| Pod de test tirant une image de l'ACR | Image tirée sans secret (identité kubelet + AcrPull) |
| `kubectl get nodes` via `kubelogin` | Authentification Entra ID, droits Azure RBAC |


### Application et HTTPS

| Test | Résultat |
|---|---|
| `kubectl -n ibai get pods,gateway` | Backend, frontend Running ; Gateway Programmed |
| Connexion backend → MySQL (`10.0.2.10:3306`) | OK depuis snet-aks ; base importée (15 tables) |
| `kubectl -n ibai get certificate` | `passresto-tls` et `passresto-www-tls` : `READY = True` |
| `curl -I https://passresto.cm` | `HTTP/2 200`, certificat Let's Encrypt valide |
| `curl -I http://passresto.cm` | `301` vers `https://passresto.cm/` |

![HTTPS](docs/https.png)

### CI/CD sans secret

| Test | Résultat |
|---|---|
| `git push` sur `main` (dépôt applicatif) | Pipeline vert en ~4 min : OIDC → build → push → déploiement |
| Images dans l'ACR | Tag = commit court (`499f90c`) à côté de l'image manuelle `v1` |
| Secrets du dépôt GitHub | Aucun : seulement 3 variables publiques (client, tenant, abonnement) |
| `kubectl -n ibai get deploy -o wide` | Déploiements sur l'image `:499f90c` |

![Pipeline](docs/pipeline-success.jpeg)

![Fédération OIDC](docs/oidc-federation.jpeg)

![Images ACR](docs/images-acr.jpeg)

### Identités et secrets

| Test | Résultat |
|---|---|
| `nslookup` du coffre depuis un pod AKS | `10.0.5.4` (point de terminaison privé) |
| `nslookup` du coffre depuis l'extérieur | IP publique, filtrée par le pare-feu du coffre |
| Pod de test avec le ServiceAccount `ibai-backend` | 5 secrets lus depuis le coffre via Workload Identity |
| Secrets Kubernetes créés à la main | Supprimés ; l'application fonctionne avec le Secret généré depuis le coffre |
| « Vérifier l'accès » pour Ops Ibai | Reader + VM Operator, hérités du groupe `grp-zt-ops` |
| `az aks get-credentials --admin` | Refusé : comptes locaux désactivés |
| Revue des accès | Aucun Owner/Contributor humain sur le groupe de ressources ([détail](docs/revue-acces.txt)) |

![Secrets du coffre](docs/secrets.png)

![Vérifier l'accès](docs/check-access-ops.png)

![Comptes locaux désactivés](docs/local-accounts-disabled.png)

## Problèmes rencontrés et résolus

- **Série B indisponible en France Central** pour l'abonnement Azure for Students (`SkuNotAvailable`) → diagnostic avec `az vm list-skus`, migration vers **Spain Central** (région autorisée par la policy de l'abonnement) en recréant l'infra avec Terraform.
- **Manque de capacité ponctuel** (`AllocationFailed`) sur les VM puis sur AKS → taille définie **par VM** dans une table `locals` (`for_each`), autre taille pour le pool AKS.
- **Quota de 6 vCPU régionaux** → arbitrage entre nœuds AKS et VM ; jumpbox arrêtée quand le cluster tourne. Limite identifiée : pas de nœud supplémentaire (*surge*) possible pour une mise à niveau d'AKS.
- **istiod en `Pending` (CPU insuffisant)** → analyse des *requests* vs consommation réelle, passage à 2 nœuds.
- **ingress-NGINX retiré** (fin de maintenance upstream) → choix de **Gateway API** avec le module Istio managé d'AKS.
- **Délégation DNS** : les serveurs de noms du registrar ne servaient pas la zone → zone **Azure DNS** gérée en Terraform et délégation chez le registrar.
- **Fédération OIDC refusée** (`AADSTS700213`) → GitHub inclut désormais les **ID immuables** du propriétaire et du dépôt dans le *subject* ; règle de fédération mise à jour (protection contre la réutilisation d'un nom de dépôt).
- **`az aks command invoke` renvoie un succès même si `kubectl` échoue** → lecture du champ `exitCode` dans le pipeline pour ne pas afficher de faux succès.
- **Dérive Terraform** (`upgrade_settings` ajoutés par Azure) → valeurs par défaut inscrites dans le code pour qu'il reste la source de vérité.
- **Cohérence à terme de l'API** dans une région récente (faux 404, dérive du state) → resynchronisation du state, `-parallelism` réduit.
- **IPv6 non routé sur certains réseaux** (Terraform et `az` bloqués) → diagnostic `ping` / `ping -4`, IPv6 désactivé le temps de la session.
- **Coupure réseau pendant un `apply`** (`RoleAssignmentExists` à la relance) → ressource rattachée au state avec `terraform import`.
- **Désaccord entre l'éditeur et Terraform** sur le schéma du provider → `terraform validate` fait foi (il utilise la version réellement installée).
- **Provider figé en 3.0.0** → passage à `azurerm ~> 4.0` et adaptation aux arguments renommés.

## Structure

```
infra/
├── main.tf          # providers + resource group
├── backend.tf       # state distant (Azure Storage, auth Entra ID)
├── variables.tf
├── outputs.tf       # IDs, IP privées, ACR, AKS, DNS, identité GitHub
├── network.tf       # VNet + sous-réseaux
├── security.tf      # NSG + ASG + associations
├── compute.tf       # NIC, VM (for_each), Azure Bastion (activable)
├── containers.tf    # ACR, AKS, rôles AcrPull et administration du cluster
├── dns.tf           # zone Azure DNS passresto.cm
├── identity.tf      # identités GitHub et backend, fédérations OIDC, rôle personnalisé, RBAC namespace
├── keyvault.tf      # Key Vault, point de terminaison privé, zone DNS privée
└── users.tf         # utilisateurs, groupes, rôle personnalisé VM Operator
k8s/
├── backend.yaml         # Deployment + Service + PVC (uploads)
├── frontend.yaml        # Deployment + Service
├── gateway.yaml         # Gateway HTTPS + routes + redirection HTTP → HTTPS
├── keyvault.yaml        # ServiceAccount + SecretProviderClass (Workload Identity)
└── cluster-issuer.yaml  # Let's Encrypt (ACME, défi HTTP-01 via Gateway API)
```

Le code de l'application et son workflow `.github/workflows/ci.yml` sont dans un **dépôt applicatif séparé** : l'infrastructure et l'application ont des cycles de vie différents.

## Déploiement

Prérequis : Azure CLI, Terraform ≥ 1.6, kubectl + kubelogin, Helm, un abonnement Azure, une clé SSH (`ssh-keygen -t rsa -b 4096 -f ~/.ssh/azure_zt`).

```bash
az login
cd infra
cp terraform.tfvars.example terraform.tfvars   # subscription_id, my_ip, location
terraform init
terraform apply                                # infra (sans Bastion)
terraform apply -var="bastion_enabled=true"    # avec Bastion, le temps d'une session
```

Cluster et application :

```bash
az aks get-credentials -g rg-zt-lab -n aks-zt
kubelogin convert-kubeconfig -l azurecli

# Secrets de l'application : rangés dans Key Vault (jamais dans Git ni dans le state)
az keyvault secret set --vault-name <coffre> -n database-url --file <fichier local>

kubectl create namespace ibai

# cert-manager avec le support de Gateway API
helm repo add jetstack https://charts.jetstack.io
helm install cert-manager jetstack/cert-manager -n cert-manager --create-namespace \
  --set crds.enabled=true \
  --set config.apiVersion=controller.config.cert-manager.io/v1alpha1 \
  --set config.kind=ControllerConfiguration \
  --set config.enableGatewayAPI=true

kubectl apply -f k8s/
```

Les déploiements suivants sont faits par la CI/CD à chaque push sur `main` du dépôt applicatif.

Fin de session (maîtrise des coûts) :

```bash
terraform apply                                # supprime Bastion
az aks stop -g rg-zt-lab -n aks-zt
az vm deallocate -g rg-zt-lab -n vm-zt-db --no-wait
az vm deallocate -g rg-zt-lab -n vm-zt-jumpbox --no-wait
```

Suppression complète : `terraform destroy`

## Avancement

- [x] J1 : backend distant, VNet, sous-réseaux, NSG, ASG
- [x] J2 : VM sans IP publique, Azure Bastion, MySQL, tests Network Watcher
- [x] J3 : Azure Container Registry + AKS (Entra ID, Azure RBAC, CNI Overlay)
- [x] J4 : déploiement de l'application, Gateway API (Istio), Azure DNS, HTTPS Let's Encrypt
- [x] J5 : CI/CD GitHub Actions sans secret (OIDC), rôle personnalisé, RBAC par namespace
- [x] J6 : Key Vault privé + Workload Identity, utilisateurs/groupes, rôle personnalisé, comptes locaux AKS désactivés, revue des accès
- [ ] J7 : Azure Policy, budget, Azure Monitor (KQL), sauvegarde de la VM
- [ ] Bonus : déploiement GitOps avec Argo CD, chart Helm, IP publique statique en Terraform
