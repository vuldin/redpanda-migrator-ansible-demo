# Source Cluster Outputs
output "source_public_ips" {
  description = "Public IPs of source cluster nodes"
  value       = google_compute_instance.source[*].network_interface[0].access_config[0].nat_ip
}

output "source_private_ips" {
  description = "Private IPs of source cluster nodes"
  value       = google_compute_instance.source[*].network_interface[0].network_ip
}

output "source_hostnames" {
  description = "Hostnames of source cluster nodes"
  value       = google_compute_instance.source[*].name
}

# Target Cluster Outputs
output "target_public_ips" {
  description = "Public IPs of target cluster nodes"
  value       = google_compute_instance.target[*].network_interface[0].access_config[0].nat_ip
}

output "target_private_ips" {
  description = "Private IPs of target cluster nodes"
  value       = google_compute_instance.target[*].network_interface[0].network_ip
}

output "target_hostnames" {
  description = "Hostnames of target cluster nodes"
  value       = google_compute_instance.target[*].name
}

# Connection Information
output "source_bootstrap_servers" {
  description = "Bootstrap servers for source cluster (public)"
  value       = join(",", [for ip in google_compute_instance.source[*].network_interface[0].access_config[0].nat_ip : "${ip}:9092"])
}

output "target_bootstrap_servers" {
  description = "Bootstrap servers for target cluster (public)"
  value       = join(",", [for ip in google_compute_instance.target[*].network_interface[0].access_config[0].nat_ip : "${ip}:9092"])
}

output "source_schema_registry_url" {
  description = "Schema Registry URL for source cluster"
  value       = "https://${google_compute_instance.source[0].network_interface[0].access_config[0].nat_ip}:8081"
}

output "target_schema_registry_url" {
  description = "Schema Registry URL for target cluster"
  value       = "https://${google_compute_instance.target[0].network_interface[0].access_config[0].nat_ip}:8081"
}

# Ansible Inventory
output "source_inventory_path" {
  description = "Path to source cluster Ansible inventory"
  value       = local_file.source_inventory.filename
}

output "target_inventory_path" {
  description = "Path to target cluster Ansible inventory"
  value       = local_file.target_inventory.filename
}

output "combined_inventory_path" {
  description = "Path to combined Ansible inventory file"
  value       = local_file.combined_inventory.filename
}

# SSH Commands
output "ssh_source_0" {
  description = "SSH command for source-0"
  value       = "ssh -i ${var.private_key_path} ${var.ssh_user}@${google_compute_instance.source[0].network_interface[0].access_config[0].nat_ip}"
}

output "ssh_target_0" {
  description = "SSH command for target-0"
  value       = "ssh -i ${var.private_key_path} ${var.ssh_user}@${google_compute_instance.target[0].network_interface[0].access_config[0].nat_ip}"
}

# Environment Variables for Migrator
output "migrator_env" {
  description = "Environment variables for migrator docker-compose"
  value       = <<-EOT
    # Add to your shell or .env file:
    export SOURCE_BROKER_0=${google_compute_instance.source[0].network_interface[0].access_config[0].nat_ip}
    export SOURCE_BROKER_1=${google_compute_instance.source[1].network_interface[0].access_config[0].nat_ip}
    export SOURCE_BROKER_2=${google_compute_instance.source[2].network_interface[0].access_config[0].nat_ip}
    export SOURCE_SR_HOST=${google_compute_instance.source[0].network_interface[0].access_config[0].nat_ip}
    export TARGET_BROKER_0=${google_compute_instance.target[0].network_interface[0].access_config[0].nat_ip}
    export TARGET_BROKER_1=${google_compute_instance.target[1].network_interface[0].access_config[0].nat_ip}
    export TARGET_BROKER_2=${google_compute_instance.target[2].network_interface[0].access_config[0].nat_ip}
    export TARGET_SR_HOST=${google_compute_instance.target[0].network_interface[0].access_config[0].nat_ip}
    export SOURCE_0_IP=${google_compute_instance.source[0].network_interface[0].access_config[0].nat_ip}
    export SOURCE_1_IP=${google_compute_instance.source[1].network_interface[0].access_config[0].nat_ip}
    export SOURCE_2_IP=${google_compute_instance.source[2].network_interface[0].access_config[0].nat_ip}
    export TARGET_0_IP=${google_compute_instance.target[0].network_interface[0].access_config[0].nat_ip}
    export TARGET_1_IP=${google_compute_instance.target[1].network_interface[0].access_config[0].nat_ip}
    export TARGET_2_IP=${google_compute_instance.target[2].network_interface[0].access_config[0].nat_ip}
  EOT
}
