variable "os_version" {
  type        = string
  description = "The version (fqid) of 9front to download and install"
}

variable "architecture" {
  type = object({
    name  = string
    image = string
    qemu  = string
  })
  description = "The type of CPU to use when building"
}

variable "machine_type" {
  default     = "pc"
  type        = string
  description = "The type of machine to use when building"
}

variable "cpu_type" {
  default     = "qemu64"
  type        = string
  description = "The type of CPU to use when building"
}

variable "memory" {
  default     = 4096
  type        = number
  description = "The amount of memory to use when building the VM in megabytes"
}

variable "cpus" {
  default     = 2
  type        = number
  description = "The number of cpus to use when building the VM"
}

variable "disk_size" {
  default     = "256G"
  type        = string
  description = "The size of the hard disk of the VM, with a unit suffix (for example 256G)"
}

variable "checksum" {
  type        = string
  description = "The sha256 of the upstream .iso.gz as published by 9front. Verified by build.sh before decompression; unused by Packer."
}

variable "iso_path" {
  type        = string
  description = "Absolute path to the decompressed ISO produced by build.sh"
}

variable "root_password" {
  # 9front's auth/changeuser rejects passwords shorter than 8 chars.
  default     = "runner123"
  type        = string
  description = "The password for the hostowner (glenda) and the secondary user; must be 8+ chars to satisfy auth/changeuser"
}

variable "secondary_user_username" {
  default     = "runner"
  type        = string
  description = "The name for the secondary user"
}

variable "hostname" {
  default     = "runnervmg1sw1"
  type        = string
  description = "The sysname of the installed system, which also names its auth server"
}

variable "authdom" {
  default     = "9front"
  type        = string
  description = "The authentication domain served by the installed system"
}

variable "drawterm" {
  type        = string
  description = "Absolute path to the host drawterm binary used to provision the guest over rcpu"
}

variable "rcpu_host_port" {
  default     = 17019
  type        = number
  description = "The host port forwarded to the guest's rcpu listener (tcp!*!17019)"
}

variable "auth_host_port" {
  default     = 10567
  type        = number
  description = "The host port forwarded to the guest's auth server (tcp!*!567)"
}

variable "qmp_socket" {
  default     = ""
  type        = string
  description = "Path of a QMP socket for driving the build interactively; empty for none"
}

variable "headless" {
  default     = false
  description = "When this value is set to `true`, the machine will start without a console"
}

variable "use_default_display" {
  default     = true
  type        = bool
  description = "If true, do not pass a -display option to qemu, allowing it to choose the default"
}

variable "display" {
  default     = "cocoa"
  description = "What QEMU -display option to use"
}

locals {
  vm_name = "9front-${var.os_version}-${var.architecture.name}.img"

  rcpu_environment = [
    "DRAWTERM=${var.drawterm}",
    "RCPU_PORT=${var.rcpu_host_port}",
    "AUTH_PORT=${var.auth_host_port}",
    "PASS=${var.root_password}",
  ]
}

source "qemu" "qemu" {
  machine_type = var.machine_type
  cpus         = var.cpus
  memory       = var.memory
  net_device   = "virtio-net"

  disk_interface = "virtio"
  disk_size      = var.disk_size

  format = "raw"

  headless            = var.headless
  use_default_display = var.use_default_display
  display             = var.display
  accelerator         = "none"
  qemu_binary         = "qemu-system-${var.architecture.qemu}"

  boot_wait = "15s"

  # Slow per-character typing so QEMU's PS/2 input buffer has time to
  # consume every keystroke; at full speed password and confirmation
  # occasionally diverge by a dropped character.
  boot_key_interval = "50ms"

  # 9front has no scripted installer. The ISO is booted in text mode
  # (`vgasize=text`) so rio never starts, and the interactive `inst/start`
  # installer is walked through over the console. These steps are
  # fqid-specific and need re-validating whenever the release changes.
  boot_steps = concat(
    [
      ["<enter><wait5s>", "bootargs"],
      ["<enter><wait5s>", "user[glenda]"],
      ["text<enter><wait10s>", "vgasize, Boot in text mode, no rio"],
      ["inst/start<enter><wait5s>", "Launch the installer"],

      ["confignet<enter><wait5s>", "confignet"],
      ["automatic<enter><wait10s>", "automatic"],

      ["configfs<enter><wait5s>", "Task to do: configfs"],
      ["<enter><wait5s>", "File system: cwfs64x"],
      ["<enter><wait5s>", "Task to do: partdisk"],
      ["sdF0<enter><wait5s>", "The following disk devices were found"],
      ["mbr<enter><wait5s>", "Install mbr or gpt"],
      ["w<enter>q<enter><wait5s>", "fdisk"],
      ["<enter><wait5s>", "Task to do: prepdisk"],
      ["<enter><wait5s>", "Plan 9 partition to subdivide"],
      ["w<enter>q<enter><wait5s>", "disk/prep"],

      ["<enter><wait5s>", "Task to do: mountfs"],
      ["<enter><wait5s>", "Cwfs cache partition: /dev/sdF0/fscache"],
      ["<enter><wait5s>", "Cwfs worm partition: /dev/sdF0/fsworm"],
      ["<enter><wait5s>", "Cwfs other partition: /dev/sdF0/other"],
      ["<enter><wait10s>", "Ream the filesystem: yes"],

      ["mountdist<enter><wait5s>", "Task to do: mountdist"],
      ["<enter><wait5s>", "Distribution disk: /"],
      ["<enter><wait5s>", "Location of archives: /"],

      ["copydist<enter><wait10m>", "Task to do: copydist"],

      ["ndbsetup<enter><wait5s>", "Task to do: ndbsetup"],
      ["${var.hostname}<enter><wait5s>", "sysname"],

      ["tzsetup<enter><wait5s>", "Task to do: tzsetup"],
      ["GMT<enter><wait5s>", "Time Zone"],

      ["bootsetup<enter><wait5s>", "Task to do: bootsetup"],
      ["<enter><wait5s>", "Plan 9 FAT partition: /dev/sdF0/9fat"],
      ["yes<enter><wait5s>", "Install the Plan 9 master boot record"],
      ["yes<enter><wait5s>", "Mark the Plan 9 partition active"],

      # A leading `!` at an installer prompt runs the rest as an rc command.
      ["!hget http://{{ .HTTPIP }}:{{ .HTTPPort }}/resources/install.sh >/tmp/install.sh && rc /tmp/install.sh ${var.hostname} ${var.authdom}<enter><wait10s>", "Configure the installed system as a cpu+auth server"],

      ["finish<enter><wait1m>", "Task to do: finish (reboots into the installed system)"],

      # With service=cpu and an empty nvram, factotum asks for the
      # hostowner key at boot and writes it to nvram.
      ["glenda<enter><wait2s>", "authid"],
      ["${var.authdom}<enter><wait2s>", "authdom"],
      ["<enter><wait2s>", "secstore key (empty = none)"],
      ["${var.root_password}<wait1s><enter><wait3s>", "password"],
      ["${var.root_password}<wait1s><enter><wait3s>", "confirm password"],
      ["<enter><wait1m>", "enable legacy p9sk1: no; cpurc starts keyfs and the listeners"],
    ],

    # auth/changeuser needs the console: keyfs is mounted only in the
    # namespace cpurc started it from.
    [for user in ["glenda", var.secondary_user_username] : [
      ["auth/changeuser ${user}<enter><wait2s>", "Add ${user} to the auth database"],
      ["${var.root_password}<wait1s><enter><wait1s>", "changeuser ${user}: password"],
      ["${var.root_password}<wait1s><enter><wait1s>", "changeuser ${user}: confirm"],
      ["<enter><wait1s>", "changeuser ${user}: assign new Inferno/POP secret (empty)"],
      ["<enter><wait1s>", "changeuser ${user}: Expiration date or never (default)"],
      ["<enter><wait1s>", "changeuser ${user}: Post id"],
      ["<enter><wait1s>", "changeuser ${user}: User's full name"],
      ["<enter><wait1s>", "changeuser ${user}: Department #"],
      ["<enter><wait1s>", "changeuser ${user}: User's email address"],
      ["<enter><wait3s>", "changeuser ${user}: Sponsor's email address"],
    ]]...
  )

  # 9front has no SSH server. Provisioning runs over rcpu with drawterm
  # through the shell-local provisioners below.
  communicator     = "none"
  shutdown_timeout = "5m"

  qemuargs = concat(
    [
      ["-cpu", var.cpu_type],
      ["-monitor", "none"],
      ["-accel", "hvf"],
      ["-accel", "kvm"],
      ["-accel", "tcg"],
      ["-netdev", "user,id=user.0,hostfwd=tcp:127.0.0.1:${var.rcpu_host_port}-:17019,hostfwd=tcp:127.0.0.1:${var.auth_host_port}-:567"],

      # once=d boots from the CD-ROM on the first guest boot only; after the
      # installer reboots, order=c falls through to the now-bootable HDD.
      ["-boot", "once=d,order=c,strict=off"],
    ],
    [for socket in compact([var.qmp_socket]) : ["-qmp", "unix:${socket},server=on,wait=off"]],
  )

  # build.sh has already downloaded, verified, and decompressed the ISO.
  iso_checksum = "none"
  iso_urls     = ["file://${var.iso_path}"]

  http_directory   = "."
  output_directory = "output"
  vm_name          = local.vm_name
}

packer {
  required_plugins {
    qemu = {
      version = "~> 1.1.3"
      source  = "github.com/hashicorp/qemu"
    }
  }
}

build {
  sources = ["qemu.qemu"]

  provisioner "shell-local" {
    environment_vars = concat(local.rcpu_environment, ["RCPU_USER=glenda"])
    inline           = ["./rcpu.sh resources/provision.sh ${var.secondary_user_username}"]
  }

  provisioner "shell-local" {
    environment_vars = concat(local.rcpu_environment, ["RCPU_USER=${var.secondary_user_username}"])
    inline           = ["./rcpu.sh resources/home.sh"]
  }

  provisioner "shell-local" {
    environment_vars = concat(local.rcpu_environment, ["RCPU_USER=glenda"])
    inline           = ["./rcpu.sh resources/custom.sh ${var.secondary_user_username}"]
  }

  provisioner "shell-local" {
    environment_vars = concat(local.rcpu_environment, ["RCPU_USER=glenda"])
    inline           = ["./rcpu.sh resources/shutdown.sh"]
  }

  post-processor "shell-local" {
    inline = ["./bundle.sh output/${local.vm_name}"]
  }
}
