#!/usr/bin/env bash
# Runs the Maestro E2E flows against the staging API, locally and in CI.
#
#   scripts/e2e/run.sh [--device <id>] [--include-tags <tags>] [flow ...]
#
# Without flows it runs every flow in .maestro/flows. Flows are files, not
# directories, because each one runs on its own. Examples:
#
#   scripts/e2e/run.sh --include-tags core
#   scripts/e2e/run.sh .maestro/flows/05_reaction.yaml
#
# Needs: the E2E app installed on one booted device (see .maestro/README.md),
# .env in the project root, and E2E_IDP_EMAIL / E2E_IDP_PASSWORD.
#
# Results go to $E2E_OUTPUT_DIR (default build/e2e/<run id>): junit.xml, and
# per flow the screenshots, view hierarchy and Maestro and device logs.
set -euo pipefail

cd "$(dirname "$0")/../.."

maestro_args=()
include_tags=""
exclude_tags=""
flows=()
while [[ $# -gt 0 ]]; do
  case "$1" in
    --device)
      maestro_args+=("$1" "$2")
      shift 2
      ;;
    --include-tags)
      include_tags="$2"
      shift 2
      ;;
    --exclude-tags)
      exclude_tags="$2"
      shift 2
      ;;
    -*)
      echo "unknown option: $1" >&2
      exit 64
      ;;
    *)
      flows+=("$1")
      shift
      ;;
  esac
done
[[ ${#flows[@]} -eq 0 ]] && flows=(.maestro/flows/*.yaml)

# Prints the tags of a flow file, one per line, from its config section.
# Reads both YAML list styles, "tags: [a, b]" and "- a" lines, with or
# without quotes and trailing comments.
flow_tags() {
  awk '
    function emit(item) {
      gsub(/^[[:space:]]+|[[:space:]]+$/, "", item)
      if (item ~ /^".*"$/ || item ~ /^\047.*\047$/) item = substr(item, 2, length(item) - 2)
      if (item != "") print item
    }
    /^---/ { exit }
    { sub(/(^|[[:space:]]+)#.*/, "") }
    /^tags:/ {
      rest = $0
      sub(/^tags:[[:space:]]*/, "", rest)
      if (rest ~ /^\[/) {
        gsub(/^\[|\][[:space:]]*$/, "", rest)
        n = split(rest, items, ",")
        for (i = 1; i <= n; i++) emit(items[i])
        next
      }
      in_tags = 1
      next
    }
    in_tags && /^[[:space:]]*-/ { sub(/^[[:space:]]*-/, ""); emit($0); next }
    in_tags && /^[^[:space:]]/ { in_tags = 0 }
  ' "$1"
}

# True if the flow has one of the comma separated tags.
has_any_tag() {
  local wanted=$2 tags tag
  local -a list
  tags=$(flow_tags "$1")
  IFS=, read -ra list <<< "$wanted"
  for tag in "${list[@]}"; do
    grep -qxF -- "$tag" <<< "$tags" && return 0
  done
  return 1
}

# Maestro ignores tags when it is given a single file, so filter here. A path
# given twice runs once, as it did when Maestro got all paths in one call.
# Results are named after the file, so two flows can't share a file name.
selected=()
for f in "${flows[@]}"; do
  if [[ ! -f "$f" ]]; then
    echo "not a flow file: $f" >&2
    exit 64
  fi
  for s in ${selected[@]+"${selected[@]}"}; do
    [[ "$s" == "$f" ]] && continue 2
    if [[ "$(basename "$s")" == "$(basename "$f")" ]]; then
      echo "two flows share the file name $(basename "$f"): $s, $f" >&2
      exit 64
    fi
  done
  [[ -n "$include_tags" ]] && ! has_any_tag "$f" "$include_tags" && continue
  [[ -n "$exclude_tags" ]] && has_any_tag "$f" "$exclude_tags" && continue
  selected+=("$f")
done
if [[ ${#selected[@]} -eq 0 ]]; then
  echo "no flow matches the tags" >&2
  exit 64
fi
flows=("${selected[@]}")

if [[ -z "${E2E_IDP_EMAIL:-}" || -z "${E2E_IDP_PASSWORD:-}" ]]; then
  echo "set E2E_IDP_EMAIL and E2E_IDP_PASSWORD to the IdP test account" >&2
  exit 64
fi

# One ID per run keeps runs on different devices or CI jobs apart.
run_id="${E2E_RUN_ID:-local-$(date +%Y%m%d%H%M%S)-$RANDOM}"
# A directory per run, so runs on two devices from one checkout keep their
# results apart.
output_dir="${E2E_OUTPUT_DIR:-build/e2e/$run_id}"
rm -rf "$output_dir"
mkdir -p "$output_dir"
fixtures_env="$output_dir/fixtures.env"

finish() {
  local status=$?
  # Delete the notices of this run even when a flow failed, so their delayed
  # pushes are cancelled and the next run starts clean.
  dart run scripts/e2e/fixtures.dart cleanup --run-id "$run_id" || status=1
  # Maestro logs the typed text, as is and JSON-escaped in commands.json.
  # Keep every form of the password out of saved results. The iOS driver
  # also logs it split in two ("first character: p", "remaining text: assword"),
  # so drop the text of those lines and mask the password without its first
  # character too.
  if [[ -d "$output_dir" ]]; then
    PASSWORD="$E2E_IDP_PASSWORD" find "$output_dir" -type f \
      \( -name '*.json' -o -name '*.log' -o -name '*.txt' -o -name '*.xml' -o -name '*.html' \) \
      -exec perl -MJSON::PP -pi -e '
        BEGIN {
          my $p = $ENV{PASSWORD};
          my %forms;
          my $whole = $p;
          utf8::decode($whole);
          my @texts = ($whole);
          push @texts, substr($whole, 1) if length($whole) >= 5;
          for my $chars (@texts) {
            my $raw = $chars;
            utf8::encode($raw);
            $forms{$raw} = 1;
            for my $json (JSON::PP->new->allow_nonref, JSON::PP->new->allow_nonref->ascii) {
              (my $escaped = $json->encode($chars)) =~ s/^"|"$//g;
              utf8::encode($escaped);
              $forms{$escaped} = 1;
              (my $slashes = $escaped) =~ s{/}{\\/}g;
              $forms{$slashes} = 1;
            }
          }
          our $re = join "|", map { quotemeta } sort { length $b <=> length $a } keys %forms;
        }
        our $re;
        s/((?:first character|remaining text): ).*/$1***/;
        s/$re/***/g;
      ' {} +
  fi
  exit "$status"
}
trap finish EXIT

echo "E2E run $run_id"
dart run scripts/e2e/fixtures.dart setup --run-id "$run_id" --out "$fixtures_env"
set -a
# shellcheck disable=SC1090
source "$fixtures_env"
set +a
export MAESTRO_IDP_EMAIL="$E2E_IDP_EMAIL"
export MAESTRO_IDP_PASSWORD="$E2E_IDP_PASSWORD"
export MAESTRO_CLI_NO_ANALYTICS=1
export MAESTRO_CLI_ANALYSIS_NOTIFICATION_DISABLED=true
# The iOS driver took up to 116 s to start on a CI simulator, close to
# Maestro's default of 120 s (#734).
export MAESTRO_DRIVER_STARTUP_TIMEOUT="${MAESTRO_DRIVER_STARTUP_TIMEOUT:-300000}"

# Run each flow in its own Maestro invocation. When the iOS XCTest driver
# dies in one flow, it doesn't come back for the rest of the invocation, so
# one run used to fail every later flow with DeviceUnreachableException
# (#747). A new invocation starts a new driver.
junit_dir="$output_dir/junit"
mkdir -p "$junit_dir"
failed=0
for f in "${flows[@]}"; do
  flow=$(basename "$f" .yaml)
  echo "::group::$flow"
  maestro test \
    ${maestro_args[@]+"${maestro_args[@]}"} \
    --format junit \
    --output "$junit_dir/$flow.xml" \
    --test-output-dir "$output_dir/flows/$flow" \
    --debug-output "$output_dir/debug/$flow" \
    --flatten-debug-output \
    "$f" || failed=1
  echo "::endgroup::"
  if [[ ! -s "$junit_dir/$flow.xml" ]]; then
    # Record the flow as failed, so the summary still lists it.
    name=$(sed -n 's/^name: //p' "$f")
    name=$(printf '%s' "${name:-$flow}" | sed -e 's/&/\&amp;/g' -e 's/"/\&quot;/g' -e 's/</\&lt;/g')
    printf '<testsuites>\n<testsuite name="%s" tests="1" failures="1">\n<testcase id="%s" name="%s" classname="%s" file="%s" status="ERROR"><failure>Maestro wrote no result for this flow.</failure></testcase>\n</testsuite>\n</testsuites>\n' \
      "$name" "$name" "$name" "$name" "$f" > "$junit_dir/$flow.xml"
  fi
done

# One junit.xml for the whole run, as before: the testsuite of every flow.
{
  echo '<?xml version="1.0" encoding="UTF-8"?>'
  echo '<testsuites>'
  for f in "${flows[@]}"; do
    sed -e '/^<?xml/d' -e '/<\/\{0,1\}testsuites>/d' "$junit_dir/$(basename "$f" .yaml).xml"
  done
  echo '</testsuites>'
} > "$output_dir/junit.xml"

exit "$failed"
