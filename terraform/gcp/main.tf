# Redpanda Migrator Demo - GCP Infrastructure
# Creates 6 VMs: 3 for source cluster, 3 for target cluster

terraform {
  required_version = ">= 1.0"
  required_providers {
    google = {
      source  = "hashicorp/google"
      version = ">= 4.0"
    }
  }
}

provider "google" {
  project = var.project_name
  region  = var.region
}

# Network
resource "google_compute_network" "migrator_network" {
  name                    = "${var.deployment_prefix}-migrator-network"
  auto_create_subnetworks = false
}

# Subnets
resource "google_compute_subnetwork" "source_subnet" {
  name          = "${var.deployment_prefix}-source-subnet"
  ip_cidr_range = var.source_subnet_cidr
  region        = var.region
  network       = google_compute_network.migrator_network.id
}

resource "google_compute_subnetwork" "target_subnet" {
  name          = "${var.deployment_prefix}-target-subnet"
  ip_cidr_range = var.target_subnet_cidr
  region        = var.region
  network       = google_compute_network.migrator_network.id
}

# Firewall rules
resource "google_compute_firewall" "allow_internal" {
  name    = "${var.deployment_prefix}-allow-internal"
  network = google_compute_network.migrator_network.name

  allow {
    protocol = "tcp"
    ports    = ["0-65535"]
  }

  allow {
    protocol = "udp"
    ports    = ["0-65535"]
  }

  allow {
    protocol = "icmp"
  }

  source_ranges = [var.source_subnet_cidr, var.target_subnet_cidr]
}

resource "google_compute_firewall" "allow_ssh" {
  name    = "${var.deployment_prefix}-allow-ssh"
  network = google_compute_network.migrator_network.name

  allow {
    protocol = "tcp"
    ports    = ["22"]
  }

  source_ranges = var.allowed_ssh_ranges
}

resource "google_compute_firewall" "allow_redpanda" {
  name    = "${var.deployment_prefix}-allow-redpanda"
  network = google_compute_network.migrator_network.name

  allow {
    protocol = "tcp"
    ports    = ["9092", "9644", "8081", "8082", "33145"]
  }

  source_ranges = var.allowed_client_ranges
  target_tags   = ["redpanda"]
}

# Source cluster VMs
resource "google_compute_instance" "source" {
  count        = var.broker_count
  name         = "${var.deployment_prefix}-source-${count.index}"
  machine_type = var.machine_type
  zone         = var.zones[count.index % length(var.zones)]

  tags = ["redpanda", "source"]

  boot_disk {
    initialize_params {
      image = var.image
      size  = var.disk_size_gb
      type  = var.disk_type
    }
  }

  network_interface {
    subnetwork = google_compute_subnetwork.source_subnet.id

    access_config {
      # Ephemeral public IP
    }
  }

  metadata = {
    ssh-keys = "${var.ssh_user}:${file(var.public_key_path)}"
  }

  labels = {
    cluster     = "source"
    environment = "demo"
    deployment  = var.deployment_prefix
  }

  service_account {
    scopes = ["cloud-platform"]
  }
}

# Target cluster VMs
resource "google_compute_instance" "target" {
  count        = var.broker_count
  name         = "${var.deployment_prefix}-target-${count.index}"
  machine_type = var.machine_type
  zone         = var.zones[count.index % length(var.zones)]

  tags = ["redpanda", "target"]

  boot_disk {
    initialize_params {
      image = var.image
      size  = var.disk_size_gb
      type  = var.disk_type
    }
  }

  network_interface {
    subnetwork = google_compute_subnetwork.target_subnet.id

    access_config {
      # Ephemeral public IP
    }
  }

  metadata = {
    ssh-keys = "${var.ssh_user}:${file(var.public_key_path)}"
  }

  labels = {
    cluster     = "target"
    environment = "demo"
    deployment  = var.deployment_prefix
  }

  service_account {
    scopes = ["cloud-platform"]
  }
}

# Generate source cluster inventory (uses 'redpanda' group as expected by roles)
resource "local_file" "source_inventory" {
  content = templatefile("${path.module}/source-inventory.tpl", {
    instances    = google_compute_instance.source
    ssh_user     = var.ssh_user
    ssh_key_path = var.private_key_path
  })
  filename = "${path.module}/../../ansible/inventory/source.ini"
}

# Generate target cluster inventory
resource "local_file" "target_inventory" {
  content = templatefile("${path.module}/target-inventory.tpl", {
    instances    = google_compute_instance.target
    ssh_user     = var.ssh_user
    ssh_key_path = var.private_key_path
  })
  filename = "${path.module}/../../ansible/inventory/target.ini"
}

# Generate combined inventory for cross-cluster operations (user management, verification)
resource "local_file" "combined_inventory" {
  content = templatefile("${path.module}/inventory.tpl", {
    source_instances = google_compute_instance.source
    target_instances = google_compute_instance.target
    ssh_user         = var.ssh_user
    ssh_key_path     = var.private_key_path
  })
  filename = "${path.module}/../../ansible/inventory/hosts.ini"
}

# Generate .env file with all configuration
resource "local_file" "env_file" {
  content = templatefile("${path.module}/env.tpl", {
    project_name      = var.project_name
    deployment_prefix = var.deployment_prefix
    ssh_user          = var.ssh_user
    public_key_path   = var.public_key_path
    private_key_path  = var.private_key_path
    region            = var.region
    source_ips        = google_compute_instance.source[*].network_interface[0].access_config[0].nat_ip
    target_ips        = google_compute_instance.target[*].network_interface[0].access_config[0].nat_ip
  })
  filename = "${path.module}/../../.env"
}
