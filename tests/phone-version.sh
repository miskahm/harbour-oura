# Sourced by the two Jolla harnesses after configuring SSH. A missing feature
# must not silently lower the expectations for the build being exercised.
phone_version() {
    local version
    if [[ -z $1 ]]; then
        version=$(ssh "${options[@]}" "$phone" "rpm -q --qf '%{VERSION}' harbour-oura") || return 1
    elif [[ ${1##*/} =~ ^harbour-oura-([0-9]+\.[0-9]+\.[0-9]+)- ]]; then
        version=${BASH_REMATCH[1]}
    else
        # A renamed development package must meet the current source contract.
        version=$(awk '$1 == "Version:" {print $2}' "$2")
    fi
    if [[ $version =~ ^0\.([0-9]+)\.[0-9]+$ ]]; then
        echo "Testing harbour-oura $version" >&2
        echo "$version"
    else
        echo "Unsupported harbour-oura version: $version" >&2
        return 1
    fi
}

phone_minor() {
    local version
    version=$(phone_version "$@") || return 1
    version=${version#0.}
    echo "${version%.*}"
}
