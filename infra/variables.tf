variable "subscription_id" {
  description = "ID de l'abonnement Azure for Students"
  type        = string
  sensitive   = true
}

variable "location" {
  description = "Région Azure autorisée par la policy étudiante"
  type        = string
  default     = "spaincentral"
}

variable "prefix" {
  description = "Préfixe utilisé dans le nom de toutes les ressources"
  type        = string
  default     = "zt"
}

variable "my_ip" {
  description = "Mon IP publique, seule autorisée en SSH sur la jumpbox"
  type        = string
}

variable "tags" {
  description = "Tags appliqués à toutes les ressources"
  type        = map(string)
  default = {
    project = "azure-zerotrust-platform"
    env     = "lab"
    owner   = "lionelle"
  }
}

# jour 2

variable "admin_username" {
  description = "Utilisateur administrateur des VM"
  type        = string
  default     = "azureadmin"
}

variable "ssh_public_key_path" {
  description = "Chemin de la clé SSH publique"
  type        = string
  default     = "~/.ssh/azure_zt.pub"
}

variable "vm_size" {
  description = "Taille des VM"
  type        = string
  default     = "Standard_B2ats_v2"
}

variable "bastion_enabled" {
  description = "Créer Azure Bastion (facturé à l'heure : false en dehors des sessions)"
  type        = bool
  default     = false
}

variable "aks_node_size" {
  description = "Taille des nœuds AKS (min. 2 vCPU / 4 Go)"
  type        = string
  default     = "Standard_B2s_v2"
}
variable "aks_node_count" {
  description = "Nombre de nœuds AKS"
  type        = number
  default     = 2
}

variable "gateway_public_ip" {
  description = "IP publique de la Gateway AKS"
  type        = string
  default     = "68.221.232.101"
}

variable "alert_email" {
  type = string
}