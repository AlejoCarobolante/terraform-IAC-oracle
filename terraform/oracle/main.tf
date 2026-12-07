# 1. Buscamos la zona de disponibilidad en la región
data "oci_identity_availability_domains" "ads" {
  compartment_id = var.compartment_id
}

# 2. Buscamos la última imagen oficial de Ubuntu para procesadores ARM.
#    Solo se usa al CREAR la instancia (ver lifecycle más abajo).
data "oci_core_images" "ubuntu_arm" {
  compartment_id           = var.compartment_id
  operating_system         = "Canonical Ubuntu"
  operating_system_version = var.ubuntu_version
  shape                    = "VM.Standard.A1.Flex"
  sort_by                  = "TIMECREATED"
  sort_order               = "DESC"
}

# 3. Creamos el servidor (La instancia)
resource "oci_core_instance" "k3s_server" {
  # Usamos la primera zona de disponibilidad disponible
  availability_domain = data.oci_identity_availability_domains.ads.availability_domains[0].name
  compartment_id      = var.compartment_id
  shape               = "VM.Standard.A1.Flex"
  display_name        = "k3s-master-node"

  # Definimos la máquina virtual (todo lo que da la capa gratuita: 4 OCPU y 24 GB)
  shape_config {
    ocpus         = 4
    memory_in_gbs = 24
  }

  # La conectamos a la subred pública de network.tf
  create_vnic_details {
    subnet_id        = oci_core_subnet.k3s_public_subnet.id
    display_name     = "primary-vnic"
    assign_public_ip = true
  }

  # Instalar el sistema operativo que buscamos en el paso 2
  source_details {
    source_type = "image"
    source_id   = data.oci_core_images.ubuntu_arm.images[0].id
    # Tamaño del disco. Se puede agrandar sin recrear la VM (nunca achicar).
    boot_volume_size_in_gbs = var.boot_volume_size_gb
  }

  # Inyectar la clave SSH PÚBLICA y el script que instala todo el stack al primer arranque
  metadata = {
    ssh_authorized_keys = file(var.ssh_public_key_path)
    # Codificamos el script en base64 (requerimiento de Oracle) y se lo pasamos
    user_data = base64encode(templatefile("${path.module}/install_k3s_argo.sh", {
      k3s_version           = var.k3s_version
      ingress_nginx_version = var.ingress_nginx_version
      cert_manager_version  = var.cert_manager_version
      argocd_version        = var.argocd_version
      acme_email            = var.acme_email
    }))
  }

  lifecycle {
    # Las instancias Ampere gratis suelen no tener capacidad ("Out of host capacity"):
    # si se destruye, puede no haber forma de crear otra. Para destruirla a propósito, sacar esta línea.
    prevent_destroy = true

    ignore_changes = [
      # Oracle publica imágenes nuevas seguido. Sin esto, cada apply reemplazaría
      # el disco de arranque por uno nuevo (se borra todo lo que hay en la VM).
      source_details[0].source_id,
      # El script y la clave SSH solo se usan al crear la VM; cambiarlos no debe recrearla.
      metadata,
    ]
  }
}
