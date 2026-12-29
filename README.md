# azure-zerotrust-platform

Infrastructure Azure décrite avec **Terraform** pour héberger une application **Symfony + React + MySQL** sur **AKS**, selon une approche **Zero Trust**.

**Application :** https://passresto.cm (disponible pendant les sessions de lab ; infrastructure arrêtée le reste du temps pour maîtriser les coûts).

**Auteur :** Lionelle ADJIMI ADAMOU — M2 Ingénierie des Réseaux et des Systèmes, UVSQ · Projet personnel de préparation à l’AZ-104.

## Technologies

Terraform · Azure (VNet, NSG, VM Linux, Bastion, ACR, AKS, Key Vault, Azure DNS) · Entra ID · Azure RBAC · Kubernetes · Istio Gateway API · Workload Identity · Docker · GitHub Actions · MySQL

## Architecture et sécurité

- **Réseau segmenté :** sous-réseaux et NSG dédiés aux différents rôles.
- **VM sans IP publique :** administration de la VM Linux via Azure Bastion.
- **Accès MySQL limité :** seul le sous-réseau AKS peut accéder à la base.
- **Identités et permissions :** Entra ID et Azure RBAC avec le principe du moindre privilège.
- **Accès AKS et ACR sécurisés :** authentification Entra ID, accès à l'API AKS restreint par IP, identité managée pour récupérer les images ACR et compte administrateur ACR désactivé.
- **Gestion des secrets :** Azure Key Vault avec Private Endpoint et Workload Identity.
- **HTTPS :** certificats Let's Encrypt renouvelés automatiquement par cert-manager.
- **CI/CD sans secret :** GitHub Actions s'authentifie auprès d'Azure par fédération OIDC.
- **Infrastructure as Code :** ressources déployables et reproductibles avec Terraform.

## CI/CD

À chaque push sur la branche `main` du dépôt applicatif, GitHub Actions :

1. s’authentifie auprès d’Azure via OIDC ;
2. construit l’image Docker ;
3. publie l’image dans Azure Container Registry ;
4. déploie la nouvelle version sur AKS.

Les droits du pipeline sont limités à l’ACR et au namespace applicatif.

### Exécution du pipeline

![Pipeline GitHub Actions exécuté avec succès](docs/pipeline-success.jpeg)

### Fédération OIDC avec Microsoft Entra ID

![Fédération OIDC entre GitHub Actions et Entra ID](docs/oidc-federation.jpeg)

## Vérifications réalisées

- Connexion aux VM via Bastion, sans IP publique.
- Vérification des règles réseau avec Azure Network Watcher.
- Accès MySQL autorisé depuis AKS et bloqué depuis le réseau d’administration.

![Vérification des règles réseau avec Network Watcher](docs/nsg-test.png)

- Authentification Entra ID et Azure RBAC sur AKS.
- Récupération des images ACR sans secret.

![Images publiées dans Azure Container Registry](docs/images-acr.jpeg)

![Vérification des accès RBAC](docs/check-access-ops.png)

- Comptes locaux AKS désactivés.

![Désactivation des comptes locaux AKS](docs/local-accounts-disabled.png)

- Lecture des secrets Key Vault depuis le backend via Workload Identity.

![Secrets récupérés depuis Azure Key Vault](docs/secrets.png)

- Application déployée et accessible en HTTPS.

![Application accessible en HTTPS](docs/https.png)


## Principaux défis techniques

- **Contraintes de capacité Azure for Students :** adaptation du dimensionnement à la limite de 6 vCPU, avec une VM Linux de 2 vCPU et deux nœuds AKS de 2 vCPU chacun, ainsi que le changement de région vers Spain Central en raison de l'indisponibilité de certaines tailles de VM.
- **Mise en place de Gateway API avec Istio :** configuration de l'exposition de l'application sur AKS et gestion du trafic HTTP/HTTPS.
- **Fédération OIDC entre GitHub Actions et Microsoft Entra ID :** configuration de l'authentification sans secret pour sécuriser le pipeline CI/CD.

## Structure du projet

- `infra/` : configuration Terraform du réseau, de la sécurité, de la VM, d'AKS, du DNS, des identités et de Key Vault.
- `k8s/` : manifestes Kubernetes pour le backend, le frontend, la Gateway HTTPS et l'intégration Key Vault.
- `docs/` : captures d'écran illustrant les déploiements et les vérifications.
- Le code applicatif et le workflow CI/CD sont dans un dépôt séparé de l'infrastructure.

## Déploiement

Prérequis : Azure CLI, Terraform, kubectl, kubelogin, Helm et un abonnement Azure.

Depuis la racine du dépôt :

```bash
# Connexion à Azure
az login

# Accès au dossier Terraform
cd infra

# Initialisation de Terraform
terraform init

# Prévisualisation des changements
terraform plan

# Création ou mise à jour de l'infrastructure
terraform apply
```

Après le déploiement de l'infrastructure, les composants Kubernetes et l'application sont déployés sur AKS à l'aide des manifestes Kubernetes et du pipeline CI/CD GitHub Actions.

### Gouvernance

Azure Policy bloque automatiquement les configurations à risque, même pour un
compte Owner : ressources hors de la région choisie, IP publiques sur les
machines et SSH ouvert à Internet. Les ressources sans tag `project` sont
seulement signalées.

Exemple : la création d'une règle SSH ouverte à Internet est refusée.

![Règle SSH refusée par Azure Policy](docs/policy-deny-ssh.png)

Un budget de 20 € par mois envoie un e-mail à 50, 80 et 100 % de la dépense.

![Alerte de budget à 50 %](docs/budget-alert.png)

**À améliorer :** la règle SSH ne détecte pas encore les plages de ports
(ex. `20-30`), et le groupe de ressources géré par AKS n'est pas couvert.

### Supervision

Les journaux d'AKS et les accès au Key Vault sont centralisés dans Log Analytics.
Une alerte e-mail est prévue si le CPU ou la mémoire des nœuds dépasse 80 %, ou
si un pod de l'application redémarre en boucle.

![État des pods dans Log Analytics](docs/monitoring-pods.png)

![Règles d'alerte activées](docs/monitoring-alertes.png)