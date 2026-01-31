# GCP Project Configuration
variable "project_name" {
  description = "GCP project name"
  type        = string
}

variable "region" {
  description = "GCP region"
  type        = string
  default     = "us-central1"
}

variable "zones" {
  description = "GCP zones for VM distribution"
  type        = list(string)
  default     = ["us-central1-a", "us-central1-b", "us-central1-c"]
}

# Deployment Configuration
variable "deployment_prefix" {
  description = "Prefix for all resource names"
  type        = string
  default     = "rp-migrator"
}

# VM Configuration
variable "broker_count" {
  description = "Number of brokers per cluster"
  type        = number
  default     = 3
}

variable "machine_type" {
  description = "GCP machine type for Redpanda nodes"
  type        = string
  default     = "n2-standard-4"
}

variable "image" {
  description = "VM image"
  type        = string
  default     = "ubuntu-os-cloud/ubuntu-2204-lts"
}

variable "disk_size_gb" {
  description = "Boot disk size in GB"
  type        = number
  default     = 100
}

variable "disk_type" {
  description = "Boot disk type"
  type        = string
  default     = "pd-ssd"
}

# Network Configuration
variable "source_subnet_cidr" {
  description = "CIDR range for source cluster subnet"
  type        = string
  default     = "10.0.1.0/24"
}

variable "target_subnet_cidr" {
  description = "CIDR range for target cluster subnet"
  type        = string
  default     = "10.0.2.0/24"
}

variable "allowed_ssh_ranges" {
  description = "CIDR ranges allowed to SSH"
  type        = list(string)
  default     = ["0.0.0.0/0"]
}

variable "allowed_client_ranges" {
  description = "CIDR ranges allowed to access Redpanda ports"
  type        = list(string)
  default     = ["0.0.0.0/0"]
}

# SSH Configuration
variable "ssh_user" {
  description = "SSH username"
  type        = string
  default     = "ubuntu"
}

variable "public_key_path" {
  description = "Path to SSH public key"
  type        = string
  default     = "~/.ssh/id_rsa.pub"
}

variable "private_key_path" {
  description = "Path to SSH private key"
  type        = string
  default     = "~/.ssh/id_rsa"
}
