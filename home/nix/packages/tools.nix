{
  inputs,
  pkgs,
  pkgsUnstable,
  ...
}:
let
  unstablePkgs =
    if pkgs.stdenv.hostPlatform.system == "x86_64-linux" then
      with pkgsUnstable;
      [
        # terminal multiplexer
        herdr
        # Google
        #antigravity-cli
        #antigravity-ide-fhs
        # Anthropic
        claude-agent-acp
        # claude-code is a custom package, see packages/custom/claude-code
        #claude-code
        # OpenAI
        # codex is a custom package (needs 0.153.4+), see packages/custom/codex
        #codex
        codex-acp
      ]
    else if pkgs.stdenv.hostPlatform.system == "aarch64-linux" then
      with pkgsUnstable;
      [
        # aarch64 only packages
        # codex is a custom package (needs 0.153.4+), see packages/custom/codex
        #codex
        codex-acp
      ]
    else
      [ ];

  systemArchPackages =
    if pkgs.stdenv.hostPlatform.system == "x86_64-linux" then
      with pkgs;
      [
        # x86_64 only packages
        #google-chrome
        ledger-live-desktop
        onlyoffice-desktopeditors

        # Screen recorder
        gpu-screen-recorder
        gpu-screen-recorder-gtk
      ]
    else if pkgs.stdenv.hostPlatform.system == "aarch64-linux" then
      [
        # aarch64 only packages
      ]
    else
      [ ];

  # Disable the Video Encoder so Pipewire/Teams Screen Sharing works, while
  # enabling Vulkan (via ANGLE), zero-copy rasterization/decode, and WebGPU.
  brave_video_encoder_disabled = pkgs.brave.override {
    enableVulkan = true;
    commandLineArgs = builtins.concatStringsSep " " [
      "--use-angle=vulkan"
      "--enable-zero-copy"
      "--enable-unsafe-webgpu"
      "--enable-features=Vulkan,DefaultANGLEVulkan,VulkanFromANGLE,AcceleratedVideoDecodeLinuxGL,AcceleratedVideoDecodeLinuxZeroCopyGL,VaapiIgnoreDriverChecks,WaylandWindowDecorations"
      "--disable-features=OutdatedBuildDetector,UseChromeOSDirectVideoDecoder,AcceleratedVideoEncoder"
    ];
  };

in
{
  home.packages =
    with pkgs;
    [
      # File management
      #insync # dead to me.
      restic
      rclone
      rsync

      # Nix
      #nix-du
      nil
      nix-eval-jobs
      nix-fast-build
      nixfmt
      statix

      # Shell
      nushell

      # URL monitoring
      hey
      httpstat
      vegeta
      httping

      # File Systems
      btrfs-progs
      cryptsetup
      dosfstools
      exfat
      gptfdisk
      lvm2
      mdadm
      parted
      ntfs3g
      xfsprogs

      # Disk imagers
      #unetbootin
      #syslinux # Doesn't support aarch64
      #ventoy-full

      # CLI
      bat
      bottom
      bubblewrap
      charasay
      curlFull
      complete-alias
      dos2unix
      edid-decode
      eza
      fd
      figlet
      file
      fortune
      gptfdisk
      hello
      htop
      s-tui
      lm_sensors
      jq
      libcap
      lolcat
      ncdu
      fastfetch
      pandoc

      pciutils
      read-edid
      ripgrep
      shadow
      shellcheck
      socat
      tokei
      tree
      unzip
      usbutils
      which
      wget
      xdotool
      xan
      xxd
      zip

      age
      age-plugin-fido2-hmac
      age-plugin-ledger
      #age-plugin-tpm # Broken in age > 1.4
      age-plugin-yubikey

      # Terminal
      cool-retro-term

      # Media Players
      mpv
      vlc

      # Image Viewer
      imv

      # Diagrams
      drawio

      # Video Editor
      shotcut

      # PDF
      zathura

      # GUI
      signal-desktop
      remmina
      brave_video_encoder_disabled

      # Trezor
      trezor-suite
      #trezor-agent

      # Development
      inputs.delta.packages.${pkgs.stdenv.hostPlatform.system}.delta
      go
      golangci-lint
      gotools
      prek

      # 3D Printing
      #bambu-studio
      #orca-slicer # OSS version of Bambu Studio
    ]
    ++ unstablePkgs
    ++ systemArchPackages;
}
