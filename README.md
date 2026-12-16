# azure-zerotrust-platform

Infrastructure Azure décrite avec **Terraform** pour héberger une application **Symfony + React + MySQL** sur **AKS**, selon une approche **Zero Trust**.

**Application :** https://passresto.cm (disponible pendant les sessions de lab ; infrastructure arrêtée le reste du temps pour maîtriser les coûts)

**Auteure :** Lionelle ADJIMI ADAMOU — M2 Ingénierie des Réseaux et des Systèmes, UVSQ · Projet personnel de préparation à l’AZ-104

## Technologies

Terraform · Azure (VNet, NSG, VM Linux, Bastion, ACR, AKS, Key Vault, Azure DNS) · Entra ID · Azure RBAC · Kubernetes · Istio Gateway API · Workload Identity · Docker · GitHub Actions · MySQL

## Architecture et sécurité

![Vérification de la segmentation réseau et des règles NSG](docs/nsg-test.png)


- **Réseau segmenté :** sous-réseaux et NSG dédiés aux différents rôles.
- **VM privées :** aucune adresse IP publique ; administration via Azure Bastion.
- **Accès MySQL limité :** seul le sous-réseau AKS peut accéder à la base.
- **Identités et permissions :** Entra ID et Azure RBAC avec le principe du moindre privilège.
- **AKS et ACR privés :** authentification par identité managée ; compte administrateur ACR désactivé.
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

- Pipeline GitHub Actions exécuté avec succès après un push.

## Principaux défis techniques

- Indisponibilité de certaines tailles de VM dans la région initiale : migration vers Spain Central.
- Quotas et capacité Azure for Students : adaptation des tailles de VM et du nombre de nœuds AKS.
- Mise en place de Gateway API avec Istio pour l’exposition de l’application.
- Résolution des problèmes de fédération OIDC entre GitHub Actions et Entra ID.
- Gestion de la cohérence entre les ressources Azure et le state Terraform.

## Structure du projet

- `infra/` : configuration Terraform du réseau, de la sécurité, des VM, d’AKS, du DNS, des identités et de Key Vault.
- `k8s/` : manifestes Kubernetes pour le backend, le frontend, la Gateway HTTPS et l’intégration Key Vault.
- Le code applicatif et le workflow CI/CD sont dans un dépôt séparé de l’infrastructure.

## Déploiement

Prérequis : Azure CLI, Terraform, kubectl, kubelogin, Helm et un abonnement Azure.

```bash
az login
cd infra
terraform init
terraform apply
```

Bastion peut être activé uniquement pendant une session d’administration. À la fin du lab, les ressources sont arrêtées ou désallouées afin de limiter les coûts.

## Avancement

- [x] Infrastructure réseau et règles de sécurité
- [x] VM privées et accès via Azure Bastion
- [x] Azure Container Registry et cluster AKS
- [x] Déploiement de l’application et HTTPS
- [x] CI/CD GitHub Actions avec OIDC
- [x] Key Vault privé et Workload Identity
- [ ] Azure Policy, budget, Azure Monitor et sauvegarde de la VM
- [ ] Déploiement GitOps avec Argo CD
