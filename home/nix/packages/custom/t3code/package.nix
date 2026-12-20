{
  lib,
  callPackage,
  symlinkJoin,
  makeWrapper,
  stdenv,
  glib,
  nspr,
  nss,
  at-spi2-core,
  dbus,
  libx11,
  libxcomposite,
  libxdamage,
  libxext,
  libxfixes,
  libxrandr,
  libgbm,
  expat,
  libxcb,
  libxkbcommon,
  systemd,
  cloudflared,
  desktop-file-utils,
  alsa-lib,
  enableAzureDevOps ? false,
  azure-cli,
  azure-cli-extensions,
  enableBitbucket ? false,
  bitbucket-cli,
  enableClaude ? false,
  claude-code,
  enableCodex ? true,
  codex,
  enableCursor ? false,
  code-cursor,
  enableCursorCli ? false,
  cursor-cli,
  enableGitHub ? true,
  gh,
  enableGit ? true,
  git,
  enableGitLab ? false,
  glab,
  enableGoose ? false,
  goose-cli,
  enableGrokBuild ? false,
  grok-build,
  enableJujutsu ? false,
  jujutsu,
  enableOpencode ? false,
  opencode,
  enablePi ? false,
  pi-coding-agent,
  enableResourceMonitor ? true,
  t3code-unwrapped ? callPackage ./unwrapped.nix { },
  t3code-resource-monitor ? callPackage ./resource-monitor.nix { inherit t3code-unwrapped; },
}:

let
  # T3 downloads its headless browser at runtime, outside Nix's ELF fixup.
  browserLibraries = [
    glib
    nspr
    nss
    at-spi2-core
    dbus
    libx11
    libxcomposite
    libxdamage
    libxext
    libxfixes
    libxrandr
    libgbm
    expat
    libxcb
    libxkbcommon
    systemd
    alsa-lib
  ];

  runtimePackages =
    # T3 refreshes the user MIME cache when registering its OAuth callback.
    lib.optionals stdenv.hostPlatform.isLinux [ desktop-file-utils ]
    ++ lib.optionals enableAzureDevOps [
      (azure-cli.withExtensions [ azure-cli-extensions.azure-devops ])
    ]
    ++ lib.optionals enableBitbucket [ bitbucket-cli ]
    ++ lib.optionals enableClaude [ claude-code ]
    ++ lib.optionals enableCodex [ codex ]
    ++ lib.optionals enableCursor [ code-cursor ]
    ++ lib.optionals enableCursorCli [ cursor-cli ]
    ++ lib.optionals enableGitHub [ gh ]
    ++ lib.optionals enableGit [ git ]
    ++ lib.optionals enableGitLab [ glab ]
    ++ lib.optionals enableGoose [ goose-cli ]
    ++ lib.optionals enableGrokBuild [ grok-build ]
    ++ lib.optionals enableJujutsu [ jujutsu ]
    ++ lib.optionals enableOpencode [ opencode ]
    ++ lib.optionals enablePi [ pi-coding-agent ];

  # The resource monitor sidecar is a separate Rust binary that upstream only
  # builds in its electron-builder pipeline, not in `build:desktop`. The server
  # checks this variable before any bundled location, and the desktop app's
  # server child inherits it.
  wrapperArgs = [
    "--set-default"
    "T3CODE_CLOUDFLARED_PATH"
    (lib.getExe cloudflared)
  ]
  ++ lib.optionals (runtimePackages != [ ]) [
    "--prefix"
    "PATH"
    ":"
    (lib.makeBinPath runtimePackages)
  ]
  ++ lib.optionals stdenv.hostPlatform.isLinux [
    "--prefix"
    "LD_LIBRARY_PATH"
    ":"
    (lib.makeLibraryPath browserLibraries)
  ]
  ++ lib.optionals enableResourceMonitor [
    "--set-default"
    "T3CODE_RESOURCE_MONITOR_PATH"
    (lib.getExe t3code-resource-monitor)
  ];

in
symlinkJoin {
  pname = "t3code";
  inherit (t3code-unwrapped) version;
  __structuredAttrs = true;
  strictDeps = true;

  paths = [ t3code-unwrapped ];

  nativeBuildInputs = [ makeWrapper ];

  postBuild = lib.optionalString (wrapperArgs != [ ]) ''
    for program in "$out/bin"/*; do
      if [ "''${program##*/}" = t3code-desktop ]; then
        # The desktop session can inherit the server's T3CODE_HOME.
        wrapProgram "$program" ${lib.escapeShellArgs wrapperArgs} \
          --run 'export T3CODE_HOME="$HOME/.t3-desktop"' \
          --set T3CODE_DESKTOP_LAUNCHER_PATH "$out/bin/t3code-desktop"
      else
        wrapProgram "$program" ${lib.escapeShellArgs wrapperArgs}
      fi
    done
  '';

  passthru = {
    unwrapped = t3code-unwrapped;
    resourceMonitor = t3code-resource-monitor;
  }
  // t3code-unwrapped.passthru;

  meta = {
    # Manually inherit so that pos works
    inherit (t3code-unwrapped.meta)
      description
      homepage
      downloadPage
      changelog
      license
      maintainers
      mainProgram
      platforms
      ;
  };
}
