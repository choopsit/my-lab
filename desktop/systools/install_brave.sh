#!/usr/bin/env bash

description="Install Brave"
# author: Choops <choopsbd@gmail.com>

set -e


usage() {
    errcode="$1"

    [[ ${errcode} == 0 ]] && echo "$description"
    echo "Usage:"
    echo "  $(basename "$0") [OPTION] <OPTION>"
    echo "Options:"
    echo "  on:        Start listening to line-in"
    echo "  off:       Stop listening to line-in"
    echo -e "  -h,--help: Print this help\n"

    exit "${errcode}"
}


[[ $# -gt 1 ]] && echo -e "ERR: Too many arguments" && usage 1

if [[ $1 =~ ^-(h|-help)$ ]]; then
    usage 0
elif [[ $1 ]]; then
    echo "ERR: Bad argument"
fi

# Setting Brave repos
brave_sources="/etc/apt/sources.list.d/brave-browser-release.sources"

if ! [[ -f $brave_sources ]]; then
    brave_url="https://brave-browser-apt-release.s3.brave.com"
    brave_keyring="brave-browser-archive-keyring.gpg"

    curl -fsSLo /usr/share/keyrings/$brave_keyring $brave_url/$brave_keyring
    curl -fsSLo $brave_sources $brave_url/brave-browser.sources
fi

# Install Brave
apt update
apt install -y brave-browser

