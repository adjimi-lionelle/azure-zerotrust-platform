#!/usr/bin/env bash
# =============================================================
# Bootstrap du backend Terraform (à exécuter UNE SEULE FOIS)
# Crée le stockage qui contiendra le state Terraform.
# Fait en CLI, et non en Terraform : Terraform ne peut pas créer
# l'endroit où il stocke son propre state (l'œuf et la poule).
# =============================================================

set -euo pipefail
# -e : arrête le script dès qu'une commande échoue
# -u : erreur si on utilise une variable non définie (évite les fautes de frappe)
# -o pipefail : une erreur au milieu d'un pipe (cmd1 | cmd2) fait aussi échouer le script

# ---------- Variables ----------
LOCATION=francecentral          # région autorisée par la policy Azure for Students
RG=rg-tfstate                   # resource group dédié au state, séparé du projet
SA=sttfstatelio$RANDOM          # nom du compte de stockage : unique dans TOUT Azure,
                                # 3-24 caractères, minuscules + chiffres uniquement.
                                # $RANDOM ajoute un nombre aléatoire (0-32767) pour l'unicité
echo "Compte de stockage : $SA" # affiche le nom pour le reporter dans backend.tf

# ---------- 1. Resource group ----------
az group create -n $RG -l $LOCATION
# Crée le conteneur logique rg-tfstate dans la région choisie.
# -n = --name, -l = --location

# ---------- 2. Compte de stockage ----------
az storage account create -n $SA -g $RG -l $LOCATION \
  --sku Standard_LRS \
  --kind StorageV2 \
  --min-tls-version TLS1_2 \
  --allow-blob-public-access false \

  --allow-shared-key-access false
# --sku Standard_LRS           : redondance locale (3 copies, 1 datacenter), la moins chère
#                                (AZ-104 : LRS < ZRS < GRS < GZRS)
# --kind StorageV2             : type standard actuel (blobs, files, queues, tables)
# --min-tls-version TLS1_2     : refuse les connexions en TLS 1.0/1.1, trop faibles
# --allow-blob-public-access   : false = aucun blob ne pourra être rendu public
# --allow-shared-key-access    : false = clés d'accès désactivées ;
#                                seule une identité Entra ID + un rôle RBAC peut accéder

# ---------- 3. Droits RBAC ----------
SA_ID=$(az storage account show -n $SA -g $RG --query id -o tsv)
# Récupère l'ID complet de la ressource (/subscriptions/.../storageAccounts/...)
# --query id : extrait seulement le champ "id" (syntaxe JMESPath)
# -o tsv     : sortie en texte brut, sans guillemets, utilisable dans une variable

ME=$(az ad signed-in-user show --query id -o tsv)
# Récupère l'Object ID de ton compte dans Microsoft Entra ID

az role assignment create \
  --assignee $ME \
  --role "Storage Blob Data Contributor" \
  --scope $SA_ID
# Te donne le droit de lire/écrire/supprimer les blobs (plan de DONNÉES)
# --scope limité à CE compte de stockage = moindre privilège
# AZ-104 : Owner (plan de CONTRÔLE) ne donne PAS accès aux données des blobs

echo "Attente de la propagation du rôle RBAC (60 s)..."
sleep 60
# Une attribution de rôle peut mettre jusqu'à quelques minutes à s'appliquer

# ---------- 4. Versioning des blobs ----------
az storage account blob-service-properties update \

  --account-name $SA -g $RG --enable-versioning true
# Chaque modification du state crée une nouvelle version du blob :
# on peut restaurer un state antérieur s'il est corrompu

# ---------- 5. Conteneur du state ----------
az storage container create --name tfstate \
  --account-name $SA --auth-mode login
# Crée le conteneur "tfstate" (équivalent d'un dossier) dans le compte
# --auth-mode login : authentification avec ton identité Entra ID (pas de clé)
# Erreur 403 ? Le rôle n'est pas encore propagé : attendre et relancer

# ---------- 6. Verrou de suppression ----------
az lock create --name lock-tfstate --lock-type CanNotDelete -g $RG
# Empêche la suppression du RG et de son contenu, même par un Owner
# AZ-104 : CanNotDelete = modification OK, suppression interdite
#          ReadOnly     = ni modification, ni suppression

echo "Terminé. Reporte '$SA' dans infra/backend.tf, puis lance : terraform init -migrate-state"

# chmod +x scripts/bootstrap-tfstate.sh   # rend le script exécutable
# ./scripts/bootstrap-tfstate.sh          # le lancer