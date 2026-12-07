variable "tenancy_ocid" {
  description = "OCID del Tenancy (ID de la cuenta)"
  type        = string
}

variable "user_ocid" {
  description = "OCID del usuario de Oracle Cloud"
  type        = string
}

variable "fingerprint" {
  description = "Huella digital de tu clave API"
  type        = string
}

variable "private_key_path" {
  description = "Ruta local al archivo .pem de tu clave privada"
  type        = string
}

variable "region" {
  description = "Región de Oracle Cloud"
  type        = string
  default     = "sa-saopaulo-1"
}

variable "compartment_id" {
  description = "OCID del Compartment (la carpeta lógica en Oracle donde vivirá tu infra)"
  type        = string
}

variable "ssh_public_key_path" {
  description = "Ruta local a tu clave SSH pública (ej: ~/.ssh/id_rsa.pub)"
  type        = string
}
# --- Instancia ---

variable "ubuntu_version" {
  description = "Versión de Ubuntu para instancias NUEVAS (no afecta a la existente)"
  type        = string
  default     = "24.04"
}

variable "boot_volume_size_gb" {
  description = "Tamaño del disco en GB. La capa gratuita incluye 200 GB en total por cuenta. Solo se puede agrandar."
  type        = number
  default     = 200
}

# --- Stack que instala install_k3s_argo.sh (solo al crear la VM) ---

variable "acme_email" {
  description = "Email para la cuenta de Let's Encrypt (avisos de vencimiento de certificados)"
  type        = string
}

variable "k3s_version" {
  description = "Versión de K3s"
  type        = string
  default     = "v1.36.2+k3s1"
}

variable "ingress_nginx_version" {
  description = "Versión del controlador ingress-nginx"
  type        = string
  default     = "v1.11.1"
}

variable "cert_manager_version" {
  description = "Versión de cert-manager"
  type        = string
  default     = "v1.15.3"
}

variable "argocd_version" {
  description = "Versión de ArgoCD"
  type        = string
  default     = "v3.4.5"
}
