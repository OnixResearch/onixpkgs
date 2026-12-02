{
  lib,
  stdenvNoCC,
}:
let
  # Keep the tested Python 3.14, Vulkan loader and C/Fortran ABI together.
  cohort = import (builtins.fetchTree {
    type = "github";
    owner = "NixOS";
    repo = "nixpkgs";
    rev = "4fe25e12eb9f4c744966dd3de5a05246cf098601";
    narHash = "sha256-WrSODdZFVIs/Hh2NzC0bY+ROByi0bATg8WfePX8dPj8=";
  }) { inherit (stdenvNoCC.hostPlatform) system; };
  inherit (cohort) python314 fetchurl;
  release = "0.7.55";
  wheelVersion = "0.32.4.dev202611272152+d75a3d0a";
  releases = "https://github.com/joshuaswarren/omarchy-mlx/releases/download";
  mlx = python314.pkgs.buildPythonPackage {
    pname = "mlx-omarchy";
    version = wheelVersion;
    format = "wheel";
    src = fetchurl {
      name = "mlx_omarchy-${wheelVersion}-cp314-cp314-linux_aarch64.whl";
      url = "${releases}/v${release}/mlx_omarchy-0.32.4.dev202611272152%2Bd75a3d0a-cp314-cp314-linux_aarch64.whl";
      sha256 = "ec78267506d17f77bd82ac126d54782838c3ff060cabfdaaacccaf5badd66f40";
    };
    nativeBuildInputs = [ cohort.autoPatchelfHook ];
    buildInputs = [
      cohort.stdenv.cc.cc.lib
      cohort.gfortran.cc.lib
    ];
    postInstall = ''
      mlxDir="$out/${python314.sitePackages}/mlx"
      rm -rf "$mlxDir/share/mlx-omarchy/parakeet-1"
      rm -f "$mlxDir/bin/mlx-omarchy-ane-worker"
    '';
    preFixup = ''
      addAutoPatchelfSearchPath "$out/${python314.sitePackages}/mlx/lib"
    '';
  };
  python = python314.withPackages (_: [ mlx ]);
  pins = builtins.fromJSON (builtins.readFile ./assets.json);
  vendorArchive = fetchurl {
    url = "${releases}/v0.7.41/omarchy-mlx-vendor-wheels-v0.7.41-cp314-aarch64.tar";
    sha256 = pins.vendorArchive;
  };
  model = lib.mapAttrs (
    name: sha256:
    fetchurl {
      inherit name sha256;
      url = "https://huggingface.co/mlx-community/Qwen3-4B-Instruct-2507-4bit/resolve/${pins.modelRevision}/${name}";
    }
  ) pins.model;
  assets = cohort.runCommandLocal "mlx-review-assets" { nativeBuildInputs = [ cohort.unzip ]; } ''
    mkdir -p "$out/model" "$out/vendor-site" wheels
    ${lib.concatStringsSep "\n" (
      lib.mapAttrsToList (name: path: ''ln -s ${path} "$out/model/${name}"'') model
    )}
    tar -xf ${vendorArchive} -C wheels
    find wheels -type f -name '*.whl' ! -name 'mlx_omarchy-*.whl' -print0 | LC_ALL=C sort -z | \
      while IFS= read -r -d ''' wheel; do
        unzip -qo "$wheel" -d "$out/vendor-site"
      done
    # Match the admitted manifest's ordering by path components, not full strings.
    ${python314}/bin/python3.14 -I - "$out/vendor-site" > wheelset <<'PY'
    import hashlib
    import sys
    from pathlib import Path

    root = Path(sys.argv[1])
    for path in sorted(root.rglob("*")):
        if path.is_file():
            with path.open("rb") as f:
                digest = hashlib.file_digest(f, "sha256").hexdigest()
            print(f"{digest}  {path.relative_to(root).as_posix()}")
    PY
    echo '${pins.vendorManifest}  wheelset' | sha256sum -c
    install -m0444 wheelset "$out/vendor-site/WHEELSET.SHA256"
  '';
  render = "/dev/dri/renderD128";
  icd = "/run/opengl-driver/share/vulkan/icd.d/asahi_icd.aarch64.json";
in
cohort.writeShellApplication {
  name = "mlx-review";
  meta = {
    description = "Offline document review with pinned mlx-fast and caller-local KV reuse";
    license = lib.licenses.mit;
    platforms = [ "aarch64-linux" ];
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
    mainProgram = "mlx-review";
  };
  text = ''
    if (( EUID == 0 )); then
      echo 'mlx-review: run as an unprivileged user with access to ${render}' >&2
      exit 1
    fi
    if [[ ! -c ${render} || ! -r ${render} || ! -w ${render} || ! -r ${icd} ]]; then
      echo 'mlx-review: read/write access to ${render} and NixOS Honeykrisp is required' >&2
      exit 1
    fi
    ulimit -c 0
    exec ${lib.getExe cohort.bubblewrap} \
      --unshare-user --unshare-net --unshare-ipc --unshare-pid --unshare-uts --disable-userns \
      --cap-drop ALL --die-with-parent --new-session --clearenv \
      --ro-bind /nix/store /nix/store --ro-bind /run/opengl-driver /run/opengl-driver \
      --ro-bind /sys /sys --proc /proc --dev /dev --dev-bind ${render} ${render} \
      --tmpfs /tmp --dir /tmp/home --chdir /tmp \
      --setenv HOME /tmp/home --setenv TMPDIR /tmp --setenv MESA_SHADER_CACHE_DISABLE true \
      --setenv VK_DRIVER_FILES ${icd} --setenv LD_LIBRARY_PATH ${
        lib.makeLibraryPath [ cohort.vulkan-loader ]
      } \
      ${python}/bin/python3.14 -IB ${./review.py} ${assets} ${./assets.json} "$@"
  '';
}
