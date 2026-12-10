{
  cctools,
  copyDesktopItems,
  electron_44,
  fetchFromGitHub,
  installShellFiles,
  lib,
  libicns,
  libsecret,
  pkg-config,
  makeWrapper,
  makeDesktopItem,
  node-gyp,
  nodejs_26,
  python3,
  stdenv,
  writeDarwinBundle,
  xcbuild,
  fetchPnpmDeps,
  pnpm_12,
  pnpmConfigHook,
  pnpmBuildHook,
  cacert,
}:

stdenv.mkDerivation (
  finalAttrs:
  let
    appName = "T3 Code (Alpha)";
    electron = electron_44;
    # Upstream package.json requires Node.js 26; the nixpkgs default is still 24.
    nodejs = nodejs_26;
    pnpm = pnpm_12;
    # Keep the revision and cache version in sync with scripts/lib/third-party-licenses.ts.
    spdxLicenseData = fetchFromGitHub {
      owner = "spdx";
      repo = "license-list-data";
      rev = "c4a7237ec8f4654e867546f9f409749300f1bf4c";
      hash = "sha256-FbeeEBAg9ih6DkAsXdU6ruZwkC7A2u2zYBvblpl54q0=";
    };
    desktopIcon =
      if stdenv.hostPlatform.isDarwin then
        "assets/prod/black-macos-1024.png"
      else
        "assets/prod/black-universal-1024.png";

  in
  {
    pname = "t3code-unwrapped";
    version = "0.1.15";
    strictDeps = true;
    __structuredAttrs = true;

    src = fetchFromGitHub {
      owner = "pingdotgg";
      repo = "t3code";
      tag = "v${finalAttrs.version}";
      hash = "sha256-Xuey54cYbOaXg3RCbqgC+3+DKx/f56zhJ5CGxtPRR+I=";
    };

    # pnpm 12.26+ expands "catalog:" before matching versioned overrides like
    # `"pkg@^8": "catalog:"`, writing the resolved version into pnpm-lock.yaml.
    # pnpm 12.9.0 (in pinned nixpkgs) matches overrides before catalog expansion,
    # causing ERR_PNPM_OUTDATED_LOCKFILE. Expand affected catalog specifiers in
    # workspace manifests so both fetchPnpmDeps and pnpmConfigHook match the lockfile.
    postPatch = ''
      node <<'EOF'
      const fs = require("node:fs");
      const ws = fs.readFileSync("pnpm-workspace.yaml", "utf8");
      const section = (name) => {
        const m = ws.match(new RegExp("^" + name + ":\\r?\\n((?:[ \\t]+.*\\r?\\n|\\r?\\n|#.*\\r?\\n)*)", "m"));
        return m ? m[1] : "";
      };
      const catalog = Object.create(null);
      for (const line of section("catalog").split(/\r?\n/)) {
        const m = line.match(/^\s+["']?([^"':\s]+)["']?:\s*["']?([^"'#\s]+)["']?/);
        if (m) catalog[m[1]] = m[2];
      }
      const versionedCatalogOverrides = new Set();
      for (const line of section("overrides").split(/\r?\n/)) {
        const m = line.match(/^\s+["']?(@?[^@"':\s]+)@[^"':\s]+["']?:\s*["']?catalog:["']?/);
        if (m && catalog[m[1]]) versionedCatalogOverrides.add(m[1]);
      }
      const walk = (dir) => {
        for (const ent of fs.readdirSync(dir, { withFileTypes: true })) {
          if (ent.name === "node_modules" || ent.name === ".git") continue;
          const p = dir + "/" + ent.name;
          if (ent.isDirectory()) walk(p);
          else if (ent.name === "package.json") {
            const pkg = JSON.parse(fs.readFileSync(p, "utf8"));
            let changed = false;
            for (const field of ["dependencies", "devDependencies", "optionalDependencies", "peerDependencies"]) {
              const deps = pkg[field];
              if (!deps) continue;
              for (const name of versionedCatalogOverrides) {
                if (deps[name] === "catalog:") {
                  deps[name] = catalog[name];
                  changed = true;
                }
              }
            }
            if (changed) fs.writeFileSync(p, JSON.stringify(pkg, null, 2) + "\n");
          }
        }
      };
      walk(".");
      EOF
    '';

    nativeBuildInputs = [
      installShellFiles
      makeWrapper
      node-gyp
      nodejs
      python3
      pnpmConfigHook
      pnpmBuildHook
      pnpm
      cacert
    ]
    ++ lib.optionals stdenv.hostPlatform.isLinux [
      copyDesktopItems
      # build-browser-secret.mjs compiles native/browser-secret/main.c with
      # cc + pkg-config libsecret-1 as part of build:desktop (since 0.0.39).
      pkg-config
    ]
    ++ lib.optionals stdenv.hostPlatform.isDarwin [
      cctools.libtool
      libicns
      writeDarwinBundle
      xcbuild
    ];

    buildInputs = lib.optionals stdenv.hostPlatform.isLinux [ libsecret ];

    pnpmWorkspaces = [
      # `...` suffix is used to also include other workspace packages that are
      # directly or indirectly depended on by the listed packages, such as
      # `@t3tools/contracts` and `@t3tools/shared`.
      "@t3tools/monorepo"
      "t3..."
      "@t3tools/desktop..."
      "@t3tools/scripts..."
    ];

    pnpmDeps = fetchPnpmDeps {
      inherit pnpm;
      inherit (finalAttrs)
        pname
        version
        src
        postPatch
        pnpmWorkspaces
        ;

      fetcherVersion = 5;
      hash = "sha256-lBATfzPI5f/e/SMxxrvduwujDsrkAiJpZXd9LsOHuQQ=";
    };

    preBuild = ''
      # Upstream's public production configuration enables T3 Connect.
      cp .env.example .env

      # The license plugin otherwise downloads missing templates inside the sandbox.
      mkdir -p .generated/third-party-licenses/spdx/v3.28.0
      cp ${spdxLicenseData}/json/details/*.json .generated/third-party-licenses/spdx/v3.28.0/

      # pnpm 11 otherwise detects the package version updates below as
      # dependency drift and runs another install, including lifecycle scripts.
      export pnpm_config_verify_deps_before_run=false

      node scripts/update-release-package-versions.ts ${finalAttrs.version}

      export npm_config_nodedir=${nodejs}
      export npm_config_build_from_source=true
      export ELECTRON_SKIP_BINARY_DOWNLOAD=1
      # Exclude the `@t3tools/monorepo` workspace from the pending rebuild since
      # `vp config` needs git
      pnpm rebuild --pending "''${pnpmInstallFlags[@]}" --filter '!@t3tools/monorepo'
    '';

    pnpmBuildScript = "build:desktop";

    postBuild = ''
      pnpm vp cache clean
    '';

    # Many dependencies vendors many prebuilt native artifacts for non-host
    # platforms, and some of those binaries are statically linked. Let fixup
    # handle wrappers, shebangs, and stripping, but skip patchelf on the
    # vendored tree.
    dontPatchELF = true;
    # The tmpdir audit hook also shells out to patchelf while scanning every
    # vendored ELF for leaked build paths. That produces spurious warnings on
    # some dependencies' static foreign-platform binaries.
    noAuditTmpdir = true;

    installPhase = ''
      runHook preInstall

      mkdir --parents "$out"/libexec/t3code/apps/desktop "$out"/libexec/t3code/apps/server
      cp --recursive --no-preserve=mode node_modules "$out"/libexec/t3code
      cp --recursive --no-preserve=mode apps/server/{node_modules,dist} "$out"/libexec/t3code/apps/server
      cp --recursive --no-preserve=mode \
        apps/desktop/{package.json,node_modules,dist-electron} \
        "$out"/libexec/t3code/apps/desktop

      mkdir --parents "$out"/libexec/t3code/apps/desktop/prod-resources
      install --mode=444 ${desktopIcon} \
        "$out"/libexec/t3code/apps/desktop/prod-resources/icon.png

      find "$out"/libexec/t3code -xtype l -delete
    ''
    + lib.optionalString stdenv.hostPlatform.isLinux ''
      # Keyring helper for Chromium cookie import; the unpackaged desktop app
      # looks for it at <dist-electron>/../prod-resources/browser-secret/.
      install -D --mode=755 native/browser-secret/build/*/t3-browser-secret \
        "$out"/libexec/t3code/apps/desktop/prod-resources/browser-secret/t3-browser-secret
    ''
    + ''

      makeWrapper ${lib.getExe nodejs} "$out"/bin/t3 \
        --add-flags "$out"/libexec/t3code/apps/server/dist/bin.mjs

      makeWrapper ${lib.getExe electron} "$out"/bin/t3code-desktop \
        --add-flags "$out"/libexec/t3code/apps/desktop \
        --run 'export T3CODE_HOME="''${T3CODE_HOME:-$HOME/.t3-desktop}"' \
        --inherit-argv0 \
        ${lib.optionalString stdenv.hostPlatform.isLinux "--prefix LD_LIBRARY_PATH : ${
          lib.makeLibraryPath [ stdenv.cc.cc.lib ]
        }"}
    ''
    + lib.optionalString stdenv.hostPlatform.isDarwin ''
      # node-pty tries to chmod this helper at runtime, but the Nix store is
      # immutable by then.
      find "$out"/libexec/t3code \
        -path '*/node-pty/prebuilds/darwin-*/spawn-helper' \
        -exec chmod 755 {} +

      mkdir --parents "$out/Applications/${appName}.app/Contents/"{MacOS,Resources}
      png2icns \
        "$out/Applications/${appName}.app/Contents/Resources/t3code.icns" \
        ${desktopIcon}

      # writeDarwinBundle is a shebangless bash script; run it explicitly via
      # stdenv.shell to avoid Darwin's intermittent ENOEXEC fallback issues.
      ${stdenv.shell} ${lib.getExe writeDarwinBundle} \
        "$out" "${appName}" t3code-desktop t3code
    ''
    + ''
      mkdir --parents \
        "$out"/share/icons/hicolor/scalable/apps
      install --mode=444 ${desktopIcon} \
        "$out"/share/icons/t3code.png
      install --mode=444 assets/prod/logo.svg \
        "$out"/share/icons/hicolor/scalable/apps/t3code.svg

      runHook postInstall
    '';

    postInstall = lib.optionalString (stdenv.buildPlatform.canExecute stdenv.hostPlatform) ''
      for shell in bash fish zsh; do
        installShellCompletion --cmd t3 --"$shell" <("$out/bin/t3" --completions "$shell")
      done
    '';

    desktopItems = [
      (makeDesktopItem {
        name = "t3code";
        desktopName = appName;
        comment = "Minimal web GUI for coding agents";
        exec = "t3code-desktop %U";
        terminal = false;
        icon = "t3code";
        startupWMClass = "t3code";
        categories = [ "Development" ];
        mimeTypes = [ "x-scheme-handler/t3code" ];
      })
    ];

    passthru.updateScript = ./update.sh;

    meta = {
      description = "Minimal web GUI for coding agents";
      homepage = "https://t3.codes";
      downloadPage = "https://t3.codes/download";
      changelog = "https://github.com/pingdotgg/t3code/releases/tag/${finalAttrs.src.tag}";
      license = lib.licenses.mit;
      maintainers = with lib.maintainers; [ ];
      mainProgram = "t3code-desktop";
      inherit (nodejs.meta) platforms;
    };
  }
)
