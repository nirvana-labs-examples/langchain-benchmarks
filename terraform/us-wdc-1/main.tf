terraform {
  required_providers {
    nirvana = {
      source  = "nirvana-labs/nirvana"
      version = "~> 1.0"
    }
  }
}

# =============================================================================
# Nirvana ABS in us-wdc-1 — same shape as the main grid's Nirvana VM
# (n1-standard-4: 4 vCPU / 16 GB, 256 GB ABS boot volume), in a second region.
# Requires NIRVANA_LABS_API_KEY in the environment.
# =============================================================================

provider "nirvana" {}

variable "ssh_public_key" {
  type = string
}

variable "nirvana_project_id" {
  type = string
}

variable "nirvana_region" {
  type    = string
  default = "us-wdc-1"
}

variable "nirvana_instance_type" {
  type    = string
  default = "n1-standard-4"
}

variable "os_image_name" {
  type    = string
  default = "ubuntu-noble-2026-10-17"
}

resource "nirvana_networking_vpc" "wdc1" {
  name        = "langchain-bench-wdc1-vpc"
  region      = var.nirvana_region
  project_id  = var.nirvana_project_id
  subnet_name = "langchain-bench-wdc1-subnet"
}

resource "nirvana_networking_firewall_rule" "ssh" {
  vpc_id              = nirvana_networking_vpc.wdc1.id
  name                = "benchwdc1-ssh"
  protocol            = "tcp"
  source_address      = "0.0.0.0/0"
  destination_address = nirvana_networking_vpc.wdc1.subnet.cidr
  destination_ports   = ["22"]
}

resource "nirvana_compute_vm" "nirvana_wdc1" {
  name              = "langchain-bench-nirvana-wdc1"
  region            = var.nirvana_region
  project_id        = var.nirvana_project_id
  instance_type     = var.nirvana_instance_type
  os_image_name     = var.os_image_name
  boot_volume       = { size = 256, type = "abs" }
  public_ip_enabled = true
  subnet_id         = nirvana_networking_vpc.wdc1.subnet.id
  ssh_key           = { public_key = var.ssh_public_key }

  depends_on = [nirvana_networking_firewall_rule.ssh]
}

output "nirvana_wdc1_ip" {
  value = nirvana_compute_vm.nirvana_wdc1.public_ip
}
