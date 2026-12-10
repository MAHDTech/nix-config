#!/usr/bin/env nix-shell
#shellcheck disable=SC1008
#!nix-shell -i bash -p bash curl jq gnused gnugrep nix cacert
#
# T3 Code Nix Update Script
# Bumps unwrapped.nix to the latest stable upstream release (or the version
# given as $1, e.g. "0.0.39" or "0.0.40-nightly.20260907.1346"), syncs
# nixpkgs toolchain major versions (pnpm, nodejs, electron), then refreshes
# every pinned hash:
#   - src hash             (fetchFromGitHub, unwrapped.nix)
#   - spdxLicenseData hash (fetchFromGitHub, unwrapped.nix)
#   - pnpmDeps hash        (fetchPnpmDeps, unwrapped.nix)
#   - cargoHash            (resource-monitor.nix)
# Set FORCE=1 to recompute all hashes even when already on the target version.
# The last two are harvested from fake-hash builds against this repo's
# pinned nixpkgs, so they match what the real build will see.

set -euo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")"
REPO_ROOT="$(git rev-parse --show-toplevel)"

gh_curl() {
	curl ${GITHUB_TOKEN:+-u ":$GITHUB_TOKEN"} -fsSL "$@"
}

if [ $# -ge 1 ]; then
	VERSION="${1#v}"
else
	# releases/latest skips prereleases (nightlies) by definition.
	VERSION=$(gh_curl "https://api.github.com/repos/pingdotgg/t3code/releases/latest" |
		jq -r '.tag_name' | sed 's/^v//')
fi
TAG="v$VERSION"

CURRENT=$(sed -nE 's/^    version = "(.*)";$/\1/p' unwrapped.nix)
if [ "${FORCE:-0}" != "1" ] && [ "$CURRENT" == "$VERSION" ]; then
	echo "t3code: already at $VERSION"
	exit 0
fi
echo "t3code: $CURRENT -> $VERSION"

BACKUP_DIR="$(mktemp -d)"
cp unwrapped.nix resource-monitor.nix "$BACKUP_DIR/"
UPDATED=0
cleanup() {
	if [ "$UPDATED" != "1" ]; then
		cp "$BACKUP_DIR/unwrapped.nix" unwrapped.nix
		cp "$BACKUP_DIR/resource-monitor.nix" resource-monitor.nix
	fi
	rm -rf "$BACKUP_DIR"
}
trap cleanup EXIT

FAKE="sha256-AAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAAA="
PKGS="let
  lock = builtins.fromJSON (builtins.readFile \"$REPO_ROOT/flake.lock\");
  nixpkgs = builtins.fetchTree (builtins.getAttr lock.nodes.root.inputs.nixpkgs lock.nodes).locked;
in import nixpkgs {
  system = builtins.currentSystem;
  config.allowUnfree = true;
  overlays = [ (import $REPO_ROOT/overlays) ];
}"

# Build the given attribute of an expression with a fake hash and return the
# hash Nix reports it actually got. Only the fetcher runs, not the full build.
harvest_hash() {
	local expr="$1"
	local log hash
	set +e
	log=$(nix --extra-experimental-features 'nix-command flakes' build --no-link \
		--accept-flake-config --impure --expr "$expr" 2>&1)
	set -e
	hash=$(echo "$log" | sed -nE 's/^\s*got:\s*(sha256-\S+).*$/\1/p' | head -n1)
	if [ -z "$hash" ]; then
		echo "t3code: failed to extract hash from build output:" >&2
		echo "$log" | tail -n 30 >&2
		exit 1
	fi
	echo "$hash"
}

# --- toolchain versions (pnpm, nodejs, electron) ----------------------------
ROOT_PKG_JSON=$(gh_curl "https://raw.githubusercontent.com/pingdotgg/t3code/$TAG/package.json")
DESKTOP_PKG_JSON=$(gh_curl "https://raw.githubusercontent.com/pingdotgg/t3code/$TAG/apps/desktop/package.json")

PNPM_MAJOR=$(echo "$ROOT_PKG_JSON" | jq -r '.packageManager // empty' | sed -nE 's/^pnpm@([0-9]+)\..*$/\1/p')
NODE_MAJOR=$(echo "$ROOT_PKG_JSON" | jq -r '.engines.node // empty' | sed -nE 's/^[^0-9]*([0-9]+).*$/\1/p')
ELECTRON_MAJOR=$(echo "$DESKTOP_PKG_JSON" | jq -r '.dependencies.electron // .devDependencies.electron // empty' | sed -nE 's/^[^0-9]*([0-9]+).*$/\1/p')

sync_nixpkgs_attr() {
	local prefix="$1"
	local target_major="$2"
	[ -n "$target_major" ] || return 0
	local target_attr="${prefix}_${target_major}"
	local current_attr
	current_attr=$(sed -nE "s/^  (${prefix}_[0-9]+),$/\1/p" unwrapped.nix | head -n1)
	if [ -z "$current_attr" ] || [ "$current_attr" = "$target_attr" ]; then
		return 0
	fi
	local has_attr
	has_attr=$(nix --extra-experimental-features 'nix-command flakes' eval \
		--impure --raw --expr "if ($PKGS) ? $target_attr then \"yes\" else \"no\"")
	if [ "$has_attr" != "yes" ]; then
		echo "t3code: $VERSION requires $target_attr, which is not available in pinned nixpkgs" >&2
		exit 1
	fi
	echo "t3code: updating $current_attr -> $target_attr"
	sed -i -E "s/\b${current_attr}\b/${target_attr}/g" unwrapped.nix
}

sync_nixpkgs_attr "pnpm" "$PNPM_MAJOR"
sync_nixpkgs_attr "nodejs" "$NODE_MAJOR"
sync_nixpkgs_attr "electron" "$ELECTRON_MAJOR"

# --- src hash ---------------------------------------------------------------
echo "t3code: prefetching source"
SRC_HASH=$(nix-prefetch-url --unpack --type sha256 \
	"https://github.com/pingdotgg/t3code/archive/refs/tags/$TAG.tar.gz" 2>/dev/null |
	xargs nix-hash --to-sri --type sha256)

sed -i -E \
	-e "s|^    version = \".*\";$|    version = \"$VERSION\";|" \
	-e "/src = fetchFromGitHub \{/,/\};/ s|hash = \"sha256-.*\";|hash = \"$SRC_HASH\";|" \
	-e "/pnpmDeps = fetchPnpmDeps \{/,/\};/ s|hash = \"sha256-.*\";|hash = \"$FAKE\";|" \
	unwrapped.nix

# --- spdxLicenseData --------------------------------------------------------
SPDX_SCRIPT=$(gh_curl "https://raw.githubusercontent.com/pingdotgg/t3code/$TAG/scripts/lib/third-party-licenses.ts")
SPDX_VER=$(echo "$SPDX_SCRIPT" | sed -nE 's/^const SPDX_LICENSE_LIST_VERSION = "([^"]+)";$/\1/p' | head -n1)
SPDX_REV=$(echo "$SPDX_SCRIPT" | sed -nE 's/^const SPDX_LICENSE_LIST_REVISION = "([0-9a-f]+)";$/\1/p' | head -n1)
if [ -z "$SPDX_VER" ] || [ -z "$SPDX_REV" ]; then
	echo "t3code: failed to parse SPDX_LICENSE_LIST_{VERSION,REVISION} from scripts/lib/third-party-licenses.ts" >&2
	exit 1
fi

CURRENT_SPDX_REV=$(sed -nE '/spdxLicenseData = fetchFromGitHub \{/,/\};/ s/^\s*rev = "([^"]+)";$/\1/p' unwrapped.nix)
CURRENT_SPDX_HASH=$(sed -nE '/spdxLicenseData = fetchFromGitHub \{/,/\};/ s/^\s*hash = "(sha256-[^"]+)";$/\1/p' unwrapped.nix)
if [ "${FORCE:-0}" = "1" ] || [ "$CURRENT_SPDX_REV" != "$SPDX_REV" ]; then
	echo "t3code: prefetching spdx/license-list-data ($SPDX_VER @ $SPDX_REV)"
	SPDX_HASH=$(nix-prefetch-url --unpack --type sha256 \
		"https://github.com/spdx/license-list-data/archive/$SPDX_REV.tar.gz" 2>/dev/null |
		xargs nix-hash --to-sri --type sha256)
	sed -i -E \
		-e "/spdxLicenseData = fetchFromGitHub \{/,/\};/ s|rev = \"[^\"]+\";|rev = \"$SPDX_REV\";|" \
		-e "/spdxLicenseData = fetchFromGitHub \{/,/\};/ s|hash = \"sha256-.*\";|hash = \"$SPDX_HASH\";|" \
		-e "s|\.generated/third-party-licenses/spdx/v[0-9]+\.[0-9]+(\.[0-9]+)?|.generated/third-party-licenses/spdx/$SPDX_VER|g" \
		unwrapped.nix
else
	SPDX_HASH="$CURRENT_SPDX_HASH"
fi

# --- pnpmDeps hash ------------------------------------------------------------
echo "t3code: computing pnpmDeps hash (fake-hash build)"
PNPM_HASH=$(harvest_hash "let pkgs = $PKGS; in (pkgs.callPackage $PWD/unwrapped.nix { }).pnpmDeps")
sed -i -E \
	-e "/pnpmDeps = fetchPnpmDeps \{/,/\};/ s|hash = \"sha256-.*\";|hash = \"$PNPM_HASH\";|" \
	unwrapped.nix

# --- cargoHash (resource monitor) -------------------------------------------
echo "t3code: computing resource-monitor cargoHash (fake-hash build)"
sed -i -E "s|^  cargoHash = \"sha256-.*\";$|  cargoHash = \"$FAKE\";|" resource-monitor.nix
CARGO_HASH=$(harvest_hash "let pkgs = $PKGS; in (pkgs.callPackage $PWD/resource-monitor.nix {
	t3code-unwrapped = pkgs.callPackage $PWD/unwrapped.nix { }; }).cargoDeps")
sed -i -E "s|^  cargoHash = \"sha256-.*\";$|  cargoHash = \"$CARGO_HASH\";|" resource-monitor.nix

UPDATED=1
echo "t3code: updated to $VERSION"
echo "  src hash:   $SRC_HASH"
echo "  spdxData:   $SPDX_HASH ($SPDX_VER @ ${SPDX_REV:0:12})"
echo "  pnpmDeps:   $PNPM_HASH"
echo "  cargoHash:  $CARGO_HASH"
