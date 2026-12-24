# Other Suns — iOS build / test / TestFlight recipes

set shell := ["zsh", "-cu"]
set dotenv-load

[doc('List available recipes and their arguments.')]
_default:
    just --list

[doc('Regenerate OtherSuns.xcodeproj from project.yml using XcodeGen.')]
generate:
    xcodegen generate

[doc('Run the OrreryKit package tests on this Mac.')]
test-package:
    cd OrreryKit && swift test

[doc('Run the OrreryKit tests, then build and run the UI tests on the iPhone 17e simulator.')]
test: test-package
    xcodebuild -project OtherSuns.xcodeproj \
        -scheme OtherSuns \
        -destination 'platform=iOS Simulator,name=iPhone 17e' \
        test

[doc('Build the Release configuration for a generic iOS simulator to check that it compiles.')]
build-release:
    xcodebuild -project OtherSuns.xcodeproj \
        -scheme OtherSuns \
        -configuration Release \
        -destination 'generic/platform=iOS Simulator' \
        build

[doc('Regenerate the Xcode project, build Debug for iPhone 17e, then install and launch it in Simulator.')]
sim: generate
    mkdir -p build/RunDerivedData
    xcodebuild -project OtherSuns.xcodeproj \
        -scheme OtherSuns \
        -configuration Debug \
        -destination 'platform=iOS Simulator,name=iPhone 17e' \
        -derivedDataPath build/RunDerivedData \
        build
    xcrun simctl bootstatus 'iPhone 17e' -b
    open -a Simulator 2>/dev/null || true
    xcrun simctl install 'iPhone 17e' 'build/RunDerivedData/Build/Products/Debug-iphonesimulator/Other Suns.app'
    xcrun simctl launch 'iPhone 17e' com.jordotech.othersuns

[doc('Create build/OtherSuns.xcarchive for iOS. Requires signing and accepts optional build number and marketing version overrides.')]
archive $build_number="" $marketing_version="":
    #!/usr/bin/env zsh
    set -euo pipefail
    build_flags=()
    if [[ -n "$build_number" ]]; then
      build_flags+=(CURRENT_PROJECT_VERSION="$build_number")
    fi
    if [[ -n "$marketing_version" ]]; then
      build_flags+=(MARKETING_VERSION="$marketing_version")
    fi
    mkdir -p build
    xcodebuild -project OtherSuns.xcodeproj \
        -scheme OtherSuns \
        -destination 'generic/platform=iOS' \
        -archivePath ./build/OtherSuns.xcarchive \
        -allowProvisioningUpdates \
        "${build_flags[@]}" archive

[doc('Export build/OtherSuns.xcarchive to "build/Other Suns.ipa" using ExportOptions.plist.')]
export:
    #!/usr/bin/env zsh
    set -euo pipefail
    signing_args=()
    if [[ -n ${APP_STORE_CONNECT_API_KEY:-} && -n ${ISSUER_ID:-} ]]; then
      for key_dir in "${API_PRIVATE_KEYS_DIR:-}" "$PWD/private_keys" "$HOME/private_keys" \
          "$HOME/.private_keys" "$HOME/.appstoreconnect/private_keys"; do
        [[ -n "$key_dir" ]] || continue
        key_path="$key_dir/AuthKey_${APP_STORE_CONNECT_API_KEY}.p8"
        if [[ -f "$key_path" && -r "$key_path" ]]; then
          signing_args=(-authenticationKeyPath "$key_path" -authenticationKeyID "$APP_STORE_CONNECT_API_KEY" \
              -authenticationKeyIssuerID "$ISSUER_ID")
          break
        fi
      done
      if (( ${#signing_args} == 0 )); then
        print -u2 'App Store Connect key file not found. Set API_PRIVATE_KEYS_DIR or put the key in ~/.appstoreconnect/private_keys.'
        exit 1
      fi
    fi
    xcodebuild -exportArchive \
        -archivePath ./build/OtherSuns.xcarchive \
        -exportOptionsPlist ./ExportOptions.plist \
        -exportPath ./build \
        -allowProvisioningUpdates "${signing_args[@]}"

[doc('Upload "build/Other Suns.ipa" to App Store Connect for TestFlight processing. Requires API credentials.')]
upload-testflight api_key=env("APP_STORE_CONNECT_API_KEY") api_issuer=env("ISSUER_ID"):
    xcrun altool --upload-app --type ios \
        --file './build/Other Suns.ipa' \
        --apiKey {{ api_key }} \
        --apiIssuer {{ api_issuer }}

[doc('From a clean, pushed branch, upload to internal TestFlight from this Mac with test notes and the configured app version. On main, also pushes the uploaded build record.')]
testflight: (_testflight "keep")

[doc('From clean main, bump the version for new features or fixes, upload to internal TestFlight, publish test notes, and push the release record to main.')]
release:
    #!/usr/bin/env zsh
    set -euo pipefail
    if [[ $(git branch --show-current) != main ]]; then
      print -u2 'Run just release from a clean main checkout.'
      exit 1
    fi
    just _testflight auto

[doc('From clean main, run just release, then send that exact build to the external TestFlight group.')]
release-external:
    just release
    just promote

[doc('Send the recorded build on main, or VERSION BUILD, to the external TestFlight group. Pass check to look without changing anything.')]
[positional-arguments]
promote version="" build="" mode="publish":
    #!/usr/bin/env zsh
    set -euo pipefail
    if [[ -z ${APP_STORE_CONNECT_API_KEY:-} || -z ${ISSUER_ID:-} ]]; then
      print -u2 'Set APP_STORE_CONNECT_API_KEY and ISSUER_ID in .env first.'
      exit 1
    fi
    version=$1
    build=$2
    mode=$3
    if [[ "$version" == check && -z "$build" ]]; then
      version=""
      mode=check
    fi
    case "$mode" in
      check) option=--check-external ;;
      publish) option=--promote-external ;;
      *) print -u2 'Usage: just promote [check] or just promote VERSION BUILD [check]'; exit 1 ;;
    esac
    if [[ -z "$version" && -z "$build" ]]; then
      git fetch origin main
      record=$(git log -1 --first-parent --format=%H \
        --grep='^chore: record TestFlight build [0-9][0-9]*$' FETCH_HEAD)
      if [[ -z "$record" ]]; then
        print -u2 'No TestFlight upload is recorded on main. Run just release-external or pass VERSION BUILD.'
        exit 1
      fi
      recorded=$(git show "$record:project.yml" | grep -E '^    (MARKETING_VERSION|CURRENT_PROJECT_VERSION):')
      current=$(git show FETCH_HEAD:project.yml | grep -E '^    (MARKETING_VERSION|CURRENT_PROJECT_VERSION):')
      if [[ "$recorded" != "$current" ]]; then
        print -u2 'The upload record does not match the version and build on main. Pass VERSION BUILD.'
        exit 1
      fi
      version=$(sed -nE 's/^    MARKETING_VERSION: "([0-9.]+)"$/\1/p' <<< "$recorded")
      build=$(sed -nE 's/^    CURRENT_PROJECT_VERSION: "([0-9]+)"$/\1/p' <<< "$recorded")
    fi
    if [[ -z "$version" || "$build" != <1-> ]]; then
      print -u2 'Provide a marketing version and a positive build number, or omit both.'
      exit 1
    fi
    jwt=$(xcrun altool --generate-jwt --apiKey "$APP_STORE_CONNECT_API_KEY" --apiIssuer "$ISSUER_ID" 2>&1 | tail -1)
    printf '%s\n' "$jwt" | swift scripts/next-testflight-build.swift --token-stdin com.jordotech.othersuns "$version" "$build" "$option"

[private]
_testflight version_mode:
    #!/usr/bin/env zsh
    set -euo pipefail
    branch=$(git branch --show-current)
    if [[ -z "$branch" || -n $(git status --porcelain) ]]; then
      print -u2 'Run just testflight from a clean checkout on a branch.'
      exit 1
    fi
    if ! git rev-parse --abbrev-ref --symbolic-full-name @{u} >/dev/null 2>&1; then
      print -u2 "Branch $branch has no upstream. Push it to origin first."
      exit 1
    fi
    git fetch origin "$branch"
    git merge --ff-only FETCH_HEAD
    if [[ $(git rev-parse HEAD) != $(git rev-parse FETCH_HEAD) ]]; then
      print -u2 "Push your local $branch commits before shipping."
      exit 1
    fi
    if [[ -z ${APP_STORE_CONNECT_API_KEY:-} || -z ${ISSUER_ID:-} ]]; then
      print -u2 'Set APP_STORE_CONNECT_API_KEY and ISSUER_ID in .env first.'
      exit 1
    fi
    source=$(git rev-parse HEAD)
    just generate
    settings=$(xcodebuild -project OtherSuns.xcodeproj -scheme OtherSuns -configuration Release \
        -destination 'generic/platform=iOS' -showBuildSettings -json)
    read -r bundle_id marketing floor <<< "$(jq -er '
      .[] | select(.target == "OtherSuns") | .buildSettings |
      [.PRODUCT_BUNDLE_IDENTIFIER, .MARKETING_VERSION, .CURRENT_PROJECT_VERSION] | @tsv
    ' <<< "$settings")"
    notes=$(mktemp)
    trap 'rm -f "$notes"' EXIT
    base_marketing="$marketing"
    marketing=$(python3 scripts/plan-testflight-release.py "$base_marketing" "{{ version_mode }}" "$notes")
    jwt=$(xcrun altool --generate-jwt --apiKey "$APP_STORE_CONNECT_API_KEY" --apiIssuer "$ISSUER_ID" 2>&1 | tail -1)
    if [[ "$marketing" != "$base_marketing" ]]; then
      previous_next=$(printf '%s\n' "$jwt" | swift scripts/next-testflight-build.swift --token-stdin "$bundle_id" "$base_marketing" "$floor")
      floor=$((previous_next - 1))
    fi
    build=$(printf '%s\n' "$jwt" | swift scripts/next-testflight-build.swift --token-stdin "$bundle_id" "$marketing" "$floor")
    unset jwt
    print "Shipping $marketing ($build) from $branch to TestFlight from this Mac."
    just archive "$build" "$marketing"
    # Symbols make Sentry's stack traces readable. A failed upload must not block the release.
    sentry debug-files upload jordotech-inc/other-suns-ios build/OtherSuns.xcarchive/dSYMs ||
      print -u2 'dSYM upload to Sentry failed: run that command again once signed in (sentry auth login).'
    just export
    just upload-testflight
    if [[ "$branch" == main ]]; then
      python3 scripts/record-testflight-release.py "$source" "$base_marketing" "$marketing" "$build"
    fi
    jwt=$(xcrun altool --generate-jwt --apiKey "$APP_STORE_CONNECT_API_KEY" --apiIssuer "$ISSUER_ID" 2>&1 | tail -1)
    printf '%s\n' "$jwt" | swift scripts/next-testflight-build.swift --token-stdin "$bundle_id" "$marketing" "$build" --notes-file "$notes"
