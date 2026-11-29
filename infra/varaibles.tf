variable "subscription_id" {
  description = "ID de l'abonnement Azure for Students"
  type        = string
  sensitive   = true
}

variable "location" {
  description = "Région Azure autorisée par la policy étudiante"
  type        = string
  default     = "francecentral"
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