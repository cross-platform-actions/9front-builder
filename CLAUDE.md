# AGENTS.md — 9front-builder

## Project Overview

This is a **Packer-based VM image builder for 9front**, a Plan 9 from Bell
Labs derivative. It produces RAW disk images (zstd-compressed tar) used by the
[cross-platform-actions/action](https://github.com/cross-platform-actions/action)
GitHub Action. The build boots the 9front installer ISO via QEMU, walks the
interactive `inst/start` installer via `boot_steps`, then provisions the VM
over rcpu with drawterm. 9front has no SSH server.

**Languages:** HCL2 (Packer), rc (9front provisioners), Shell (build.sh), YAML (CI)
**No compiled source code** — this is an infrastructure/DevOps project.

## Build Commands

### Prerequisites

- [HashiCorp Packer](https://www.packer.io/) >= 1.15.1 (CI uses 1.15.1)
- [QEMU](https://www.qemu.org/)
- A C toolchain and `git`; `build.sh` builds a pinned drawterm (Linux also
  needs `libx11-dev` and `libxt-dev`)
- GNU tar (`gtar` on macOS) and `zstd`, to bundle the image

### Build an Image

```sh
./build.sh <version> <architecture> [extra-packer-args...]

# Examples:
./build.sh 11952 x86-64

# Headless (no GUI window, used in CI):
./build.sh 11952 x86-64 -var 'headless=true'
```

The script fetches the ISO and builds drawterm into `packer_cache/`, then runs
`packer init .` and `packer build` with layered variable files. Packer writes a
RAW 256G disk; a `shell-local` post-processor runs `bundle.sh`, which archives
it as `disk.img` in `output/9front-<version>-<architecture>.tar.zst` (GNU tar
`--sparse`, zstd) and removes the RAW image.

### Run a Built Image Locally

```sh
# Edit run.sh to point at the correct image, then:
./run.sh
```

### Validate Packer Template

```sh
packer init .
packer validate \
  -var os_version="11952" \
  -var iso_path=/unused \
  -var drawterm=/unused \
  -var-file var_files/x86-64.pkrvars.hcl \
  -var-file var_files/11952/x86-64.pkrvars.hcl \
  -var-file var_files/11952/common.pkrvars.hcl \
  main.pkr.hcl
```

### Format HCL Files

```sh
packer fmt main.pkr.hcl
packer fmt var_files/
```

## Testing

There is **no unit test framework**. Testing is done entirely via CI:

1. The built `.tar.zst` image is served over HTTP
2. `cross-platform-actions/action@9front` boots the VM
3. rc assertions verify: `uname` output, `sysname`, working directory, file sync

These steps are commented out until the action has a `9front` branch: GitHub
resolves every action at job setup, so the missing ref fails the whole job.

There is no way to run a single test locally. To verify changes, either build
and manually test the image with `run.sh`, or push to a branch to trigger CI.

## CI/CD (.github/workflows/build.yml)

- **Triggers:** push to any branch, tags `v*`, PRs to `master`
- **Runner:** `ubuntu-latest`
- **Matrix:** versions (11952) x architectures (x86-64)
- **Release:** on `v*` tags, creates a draft GitHub release with built images

## Project Structure

```
9front-builder/
├── main.pkr.hcl                # Main Packer template (variables, source, build)
├── build.sh                    # Build entry point
├── bundle.sh                   # Post-processor: RAW image -> disk.img in a .tar.zst
├── run.sh                      # Manual VM runner (for local testing)
├── rcpu.sh                     # Host: runs a resources/ rc script in the guest via drawterm
├── resources/
│   ├── install.sh              # Run by the installer: plan9.ini and ndb for cpu+auth server
│   ├── provision.sh            # Main provisioner (rc script: secondary user on cwfs)
│   ├── custom.sh               # Empty placeholder for custom provisioning
│   └── shutdown.sh             # Halts the guest (fshalt -h powers off)
├── var_files/
│   ├── x86-64.pkrvars.hcl     # x86-64 architecture config
│   └── <version>/
│       ├── common.pkrvars.hcl  # Version-specific settings
│       └── x86-64.pkrvars.hcl # Version+arch ISO checksum
├── .github/workflows/build.yml # CI/CD
├── changelog.md
└── readme.md
```

### Variable File Layering (applied in order)

1. `var_files/<arch>.pkrvars.hcl` — architecture-specific (qemu arch, image arch)
2. `var_files/<version>/<arch>.pkrvars.hcl` — version+arch specific (ISO checksum)
3. `var_files/<version>/common.pkrvars.hcl` — version-specific settings

## Code Style Guidelines

### rc Scripts (resources/*.sh)

- Use `#!/bin/rc` (9front's shell)
- Start with `rfork e` and `flag e +` to isolate env and fail on error
- Functions use `snake_case` naming
- Define all functions before calling them; place all calls at the bottom of
  the file
- Use `$var` for expansion; `$"var` if you need to preserve a single string
- Redirect stderr with `>[2]...` syntax; not `2>...`
- Quote any argument containing `=` (`echo 'service=cpu'`); unquoted it is
  a syntax error in rc
- 9front's rc has no `-n` (parse-only) flag; a syntax error is reported only
  when execution reaches the statement

### Shell Scripts (build.sh, bundle.sh, rcpu.sh)

- Use `#!/usr/bin/env sh` (POSIX sh on the host)
- Always set `set -eux` at the top

### HCL2 (Packer Templates)

- Variables use `snake_case` naming
- Every variable must have `type` and `description` fields
- Use `locals` block for computed/derived values
- Annotate `boot_steps` entries with inline comments describing each installer
  step:
  ```hcl
  ["<enter><wait5s>", "Accept DHCP"]
  ```
- Separate architecture-specific and version-specific config into layered var
  files

### File Naming

- All filenames are lowercase
- Use underscores for shell scripts: `provision.sh`, `cleanup.sh`
- Use hyphens for architecture names: `x86-64`
- Documentation files are lowercase: `readme.md`, `changelog.md`

### Changelog

- Follow [Keep a Changelog](https://keepachangelog.com/) format
- Follow [Semantic Versioning](https://semver.org/)
- Group changes under: Added, Changed, Fixed, Removed

## Architecture Notes

### Installation Approach

9front has no scripted installer analogous to FreeBSD's `bsdinstall`. The
installation is driven by the interactive `inst/start` rc script. Because of
this, the builder:

1. Boots the 9front installer ISO with `vgasize=text` so rio never starts
2. Walks through each installer prompt via Packer's `boot_steps` (feeding
   keystrokes over the QEMU console)
3. Steps covered: `confignet`, `configfs`, `partdisk`, `prepdisk`,
   `mountfs`, `mountdist`, `copydist`, `ndbsetup`, `tzsetup`,
   `bootsetup`, `finish`
4. Before `finish`, uses the installer prompt's `!cmd` shell escape to
   `hget` `resources/install.sh` from Packer's HTTP server and run it. It
   makes the installed system a standalone cpu+auth server: plan9.ini gets
   `service=cpu` and `nobootprompt=` (replacing `bootargs=`),
   `/cfg/<sysname>/cpurc` sets `auth=$sysname`, and the `sys=` entry in
   `/lib/ndb/local` gets `auth=<sysname> authdom=<authdom>` for in-guest
   clients. The ndb entry alone does not make `cpurc` start the auth
   server: its `ndb/query -cia` resolves `auth` by IP, and the DHCP entry
   has no `ip=`
5. On first boot with `service=cpu` and an empty nvram, factotum prompts
   for the hostowner key (authid, authdom, secstore key, password); the
   `boot_steps` answer these. `cpurc` then sees `auth` equal to the sysname,
   starts `auth/keyfs` and listens on tcp567 (authsrv) and tcp17019 (rcpu)
6. `auth/changeuser` adds `glenda` and the secondary user to the auth
   database (the `for` expression at the end of `boot_steps`). This has to
   happen on the console: keyfs is mounted at `/mnt/keys` only in the
   namespace `cpurc` started it from and posts nothing to `/srv`, so rcpu
   sessions cannot reach it

The `boot_steps` sequence is fqid-specific — any change in the 9front
installer layout requires re-validation.

### Provisioning Pipeline (after the cpu server is up)

Packer has no rcpu communicator, so the build uses `communicator = "none"`
and `shell-local` provisioners that call `rcpu.sh <script> [args]`. It runs
drawterm headless (`-G`) against the forwarded rcpu and auth ports
(`rcpu_host_port`, `auth_host_port`); drawterm exports the host root at
`/mnt/term`, so guest scripts are read in place, and it exits with the
remote `$status`.

1. `provision.sh` — creates the secondary user on cwfs (`newuser`, which
   also creates `/usr/<user>`)
2. `custom.sh` — empty placeholder for downstream customization
3. `shutdown.sh` — `fshalt -h`; Packer then waits for QEMU to exit

### Authentication

9front authenticates with factotum and dp9ik against the auth server
(`auth/keyfs` + `authsrv`), which runs on the image itself. `glenda` is the
hostowner; its nvram key and auth database password are both
`root_password`. drawterm reads the password from `$PASS`.

### ISO Fetch Pipeline

`build.sh` downloads `9front-<fqid>.<arch>.iso.gz` into `./packer_cache/`,
verifies its sha256 against the `checksum` var, decompresses to
`./packer_cache/9front-<fqid>.<arch>.iso`, and hands the absolute path to
Packer via `-var iso_path=...`. If the decompressed `.iso` already exists
the step is a no-op, so cache hits survive across runs. Packer itself sees
`iso_checksum = "none"` and `iso_urls = ["file://..."]` — it never
re-downloads.

This lives in `build.sh` (not a `null` + `shell-local` build block) so
that Packer's own builds can still run in parallel when there are
multiple. It exists because Packer's built-in go-getter decompression is
incompatible with persistent caching: go-getter stores the decompressed
ISO at `packer_cache/<url-hash>.iso` but re-verifies it against
`iso_checksum` on every run. 9front only publishes the compressed `.gz`
sha256, so the cached decompressed file never matches and Packer would
re-download 230+ MB every build.

### Adding a New 9front Version

1. Create `var_files/<fqid>/` directory
2. Add `common.pkrvars.hcl` with version-specific settings
3. Add `x86-64.pkrvars.hcl` with the `.iso.gz` sha256 from
   <https://9front.org/releases/>
4. Add the fqid to the CI matrix in `.github/workflows/build.yml`
5. Test the build: `./build.sh <fqid> x86-64` — expect `boot_steps` to need
   tuning against the new installer
6. Update `changelog.md`
