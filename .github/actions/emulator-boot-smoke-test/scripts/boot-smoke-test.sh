#!/usr/bin/env bash
set -euo pipefail

# Orchestrates the boot smoke test: the root leg (release gate), the alternate-UID
# leg (future-proofing for a possible non-root cluster, not a release gate), and the
# locale leg (wait-ready returns with the target locale applied), each in its own
# container so a failure on one leg cannot poison the next.
#
# Each leg runs as a separate script invocation (a fresh bash process) rather than a
# sourced function, so that calling it inside `if ...; then` does not suspend
# set -euo pipefail for the leg's own internal logic — a well-known bash quirk where
# errexit is not honored for commands used as an `if`/`while` condition.
#
# Usage: boot-smoke-test.sh <image> <api_level> <image_type>

script_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
image=$1
api_level=$2
image_type=$3
locale="de-DE"
overall_result=0

if [[ ! -e /dev/kvm ]]; then
    echo "ERROR: /dev/kvm is missing on this host. KVM must be enabled and passed through to the runner." >&2
    exit 1
fi
if [[ ! -w /dev/kvm ]]; then
    echo "ERROR: /dev/kvm is not writable for the current user. Check group membership (e.g. the kvm group)." >&2
    exit 1
fi

echo "::group::Boot leg (root)"
if "$script_dir/run-boot-leg.sh" "$image" "$api_level" "$image_type" "emulator-boot-root"; then
    echo "Root leg passed."
else
    echo "Root leg FAILED — this is a release gate." >&2
    overall_result=1
fi
echo "::endgroup::"

echo "::group::Boot leg (alternate UID, future-proofing only)"
if "$script_dir/run-boot-leg.sh" "$image" "$api_level" "$image_type" "emulator-boot-altuid" --user 12345:0 -e HOME=/tmp; then
    echo "Alternate-UID leg passed."
else
    echo "::warning::Alternate-UID leg failed — future-proofing for a possible non-root cluster, not a release gate."
fi
echo "::endgroup::"

echo "::group::Locale leg"
if "$script_dir/run-locale-leg.sh" "$image" "emulator-boot-locale" "$locale"; then
    echo "Locale leg passed."
else
    echo "Locale leg FAILED — this is a release gate." >&2
    overall_result=1
fi
echo "::endgroup::"

exit "$overall_result"
