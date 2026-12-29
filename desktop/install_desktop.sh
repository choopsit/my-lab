#!/usr/bin/env bash

description="Install desktop environment on debian stable (13/trixie) and sid"
# author: Choops <choopsbd@gmail.com>

set -e

debian_version="trixie"    # /!\ Change this every new stable version
scriptpath="$(dirname "$(realpath "$0")")"


usage() {
    errcode="$1"

    [[ $errcode == 0 ]] && echo "$description"

    echo "Usage:"
    echo "  ./$(basename "$0") [OPTION]"
    echo "  WRN: Must be run as 'root' or using 'sudo'"
    echo "Options:"
    echo "  -h,--help: Print this help"
    echo
}

gen_checklist() {
    local default="$1"
    local checklist=()

    for choice in $@; do
        if [[ $choice == $default ]]; then
            checklist+=("$choice" "|" "ON")
        else
            checklist+=("$choice" "|" "OFF")
        fi
    done

    for elt in ${checklist[@]}; do
        echo "$elt"
    done
}

pkgstate() {
    local pkg=$1

    if (dpkg -l | grep -q "^ii  ${pkg} "); then
        echo "ON"
    else
        echo "OFF"
    fi
}

specific_config() {
    local my_de="$1"
    local user="$2"

    dest="/etc/skel"
    if [[ $user ]]; then
        dest="/home/$user"
    fi

    if [[ $my_de == "xfce" ]]; then
        my_confs=(
            "autostart" "dconf" "xfce4" "Thunar" "terminator" "Mousepad" "galculator"
            "gtk-3.0" "gtk-4.0"
        )
        for my_conf in ${my_confs[@]}; do
            mkdir -p "$dest/.config/$my_conf"
            cp -rf "$scriptpath/dotfiles/config/$my_conf"/* "$dest/.config/$my_conf"/
        done

        mkdir -p "$dest/.local/share/xfce4"
        cp -rf "$scriptpath/dotfiles/local/share/xfce4"/* "$dest/.local/share/xfce4"/

        cp -f "$scriptpath/dotfiles/config/redshift.conf" "$dest/.config"/
    fi
}

apply_config() {
    local my_de="$1"
    local user="$2"

    # Spawn temporary minimal .vimrc and install vim-plugs
    cp -f "$scriptpath/dotfiles/vimrc_tmp" "/home/$user/.vimrc"

    vimplug_url="https://raw.githubusercontent.com/junegunn/vim-plug/master/plug.vim"
    vimplug_dest="/home/$user/.vim/autoload/plug.vim"
    su "$user" -c "mkdir -p $(dirname "$vimplug_dest")"
    su "$user" -c "curl -fLo $vimplug_dest --create-dirs $vimplug_url"
    su "$user" -c "vim +PlugInstall +qall"

    # Clean previous conf elements
    for dotfile in "profile" "bashrc" "vimrc"; do
        rm -f "/home/$user/.$dotfile"
    done

    # Deploy conf
    cp -f "$scriptpath/dotfiles/profile" "/home/$user/.profile"

    mkdir -p "/home/$user/.config/bash"
    cp -f "$scriptpath/dotfiles/config/bash"/* "/home/$user/.config/bash"/

    specific_config "$my_de" "$user"

    mkdir -p "/home/$user/.vim"
    cp -f "$scriptpath/dotfiles/vim/vimrc" "/home/$user/.vim"/

    # Fix permissions
    chown -R "$user":"$user" "/home/$user"
}

nextuser_config() {
    local my_de="$1"

    # Deploy conf
    cp -f "$scriptpath/dotfiles/profile" "/etc/skel/.profile"

    mkdir -p "/etc/skel/.config/bash"
    cp -f "$scriptpath/dotfiles/config/bash"/* "/etc/skel/.config/bash"/

    vimplug_url="https://raw.githubusercontent.com/junegunn/vim-plug/master/plug.vim"
    vimplug_dest="/etc/skel/.vim/autoload/plug.vim"
    mkdir -p $(dirname "$vimplug_dest")
    cp -f "$scriptpath/dotfiles/vim/vimrc" "/etc/skel/.vim"/
    curl -fLo $vimplug_dest --create-dirs $vimplug_url

    specific_config "$my_de"
}

lightdm_config() {
    cp -f "$scriptpath/conf/lightdm/10_my.conf" /usr/share/lightdm/lightdm.conf.d/
}

pulse_config() {
    pulse_cfg="/etc/pulse/daemon.conf"
    if [[ -f $pulse_cfg ]]; then
        pulse_param="flat-volumes = no"
        sed -e "s/; $pulse_param/$pulse_param/" -i $pulse_cfg
    fi
}

redshift_config() {
    redshift_conf="\n[redshift]\nallowed=true\nsystem=false\nusers="
    if ! (grep -qvs redshift /etc/geoclue/geoclue.conf); then
        echo -e "$redshift_conf" >> /etc/geoclue/geoclue.conf
    fi
}

tweak_papirus() {
    wget -qO- https://git.io/papirus-folders-install | sh
    papirus-folders -t Papirus-Dark -C yaru
}

add_themes_tweaks() {
    if [[ $my_de == "xfce" ]]; then
        tweak_papirus
        /usr/local/bin/colloid_gtk
        /usr/local/bin/gruvbox_icons
    fi
}

specific_packages(){
    local my_de="$1"

    # Desktop environment adaptation (adding/replacing apps)
    if [[ $my_de == "xfce" ]]; then
        apt install -y \
            slick-greeter gvfs-backends bluetooth blueman \
            redshift-gtk xfce4-docklike-plugin xarchiver \
            arc-theme papirus-icon-theme breeze-cursor-theme \
            terminator galculator clapper soundconverter sound-juicer \
            supertuxkart

        apt purge -y \
            xterm vim-tiny parole* atril* xsane* tint2* \
            gnome-keyring* gnome-terminal*  file-roller* cinnamon*

        lightdm_config
        pulse_config
        redshift_config
    fi
}

install_desktop_environment() {
    local my_de="$1"

    # Sources cleanup
    rm -f /etc/apt/sources.list
    cp -f "$scriptpath/conf/apt/$debian_version.sources" /etc/apt/sources.list.d/debian.sources
    dpkg --add-architecture i386

    apt clean -y
    apt autoclean -y

    # Add brave repo if brave selected as web-browser
    brave_sources="/etc/apt/sources.list.d/brave-browser-release.sources"
    if { [[ $my_webbrowser == "brave-browser" ]] && [[ ! -f $brave_sources ]] ; } then
        # Prerequisites install
        if ! (dpkg -l | grep -q " curl "); then
            apt update
            apt install -y curl
        fi

        # Add Brave repo
        brave_url="https://brave-browser-apt-release.s3.brave.com"
        brave_keyring="brave-browser-archive-keyring.gpg"

        curl -fsSLo /usr/share/keyrings/$brave_keyring $brave_url/$brave_keyring
        curl -fsSLo $brave_sources $brave_url/brave-browser.sources
    fi

    # System upgrade
    apt update
    apt upgrade -y

    # Desktop environment installation
    apt install -y \
        needrestart apt-listbugs \
        linux-headers-amd64 build-essential firmware-iwlwifi nfs-common \
        vim git rsync 7zip htop tree ${my_services[@]} \
        task-desktop task-$my_de-desktop $nvidia_driver \
        libreoffice-style-sifr ttf-mscorefonts-installer \
        $my_webbrowser gimp steam-installer virt-viewer

    specific_packages "$my_de"

    # System cleanup
    if { [[ $my_webbrowser != "firefox-esr" ]] && (dpkg -l | grep -q "firefox-esr") ; }; then
        apt purge -y firefox-esr
    fi

    apt autoremove --purge -y

    # deploy scripts and add themes
    "$scriptpath"/deploy_systools.sh
    add_themes_tweaks
}


[[ $2 ]] && echo "ERR: Too many arguments" && usage 1

if [[ $1 =~ ^-(h|-help)$ ]]; then
    usage 0
elif [[ $1 ]]; then
    echo "ERR: Bad argument" && usage 1
fi

# Check users permissions
if [[ $(whoami) != root ]]; then
    echo "ERR: Need higher privileges"
    exit 1
fi

# Check debian version
if [[ -f /etc/apt/sources.list ]]; then
    (grep -qE "(unstable|sid)" /etc/apt/sources.list) && debian_version="sid"
else
    for file in /etc/apt/sources.list.d/*; do
        (grep -qE "(unstable|sid)" $file) && debian_version="sid"
    done
fi

if { [[ $debian_version != "sid" ]] && [[ $(lsb_release -sc) != $debian_version ]] ; } ; then
    echo "ERR: You're not debian $debian_version or sid"
    exit 1
fi

# Prepare nvidia-driver installation if needed
nvidia_driver=""
(lspci | grep -q NVIDIA) && $nvidia_driver="nvidia-driver"

# Choose desktop environment
desktop_list=(
    "xfce"
    "gnome"
    "kde"
)

desktop_checklist=$(gen_checklist ${desktop_list[@]})

my_desktop=($(whiptail --separate-output --radiolist "Desktop Environment" \
    $((${#desktop_list[@]}+8)) 40 ${#desktop_list[@]} \
        ${desktop_checklist[@]} 3>&1 1>&2 2>&3))

# Choose web-browser
webbrowser_list=(
    "brave-browser"
    "firefox-esr"
)

[[ $debian_version == "sid" ]] && webbrowser_list+=("firefox")

webbrowser_checklist=$(gen_checklist ${webbrowser_list[@]})

my_webbrowser=($(whiptail --separate-output --radiolist "Web-browser" \
    $((${#webbrowser_list[@]}+8)) 40 ${#webbrowser_list[@]} \
        ${webbrowser_checklist[@]} 3>&1 1>&2 2>&3))

# Choose additional services
services_list=(
    "nfs-kernel-server"
    "openssh-server"
)

services_checklist=()
for service in ${services_list[@]}; do
    services_checklist+=("$service" "|" "$(pkgstate $service)")
done

my_services=($(whiptail --separate-output --checklist "Additional services" \
    $((${#services_list[@]}+8)) 40 ${#services_list[@]} \
        ${services_checklist[@]} 3>&1 1>&2 2>&3))

# Set user's config
sudo_users=()
config_users=()
for home_folder in /home/*; do
    my_user="$(basename "$home_folder")"
    if (grep -q "^$my_user:" /etc/passwd); then
        if ! (groups "$my_user" | grep -q sudo); then
            go_sudo="Add user '$my_user' to 'sudo' group ?"
            if (whiptail --yesno "$go_sudo" 8 78); then
                sudo_users+=("$my_user")
            fi
        fi

        apply_profile="Apply default $my_desktop config to $my_user's profile ?"
        if (whiptail --yesno "$apply_profile" 8 78); then
            config_users+=("$my_user")
        fi
    fi
done

# Here we go !
install_desktop_environment "$my_desktop"

nextuser_config

for sudo_user in ${sudo_users[@]}; do
    adduser "$sudo_user" sudo
done

for config_user in ${config_users[@]}; do
    apply_config "$my_desktop" "$config_user"
done

if (whiptail --yesno "Reboot and enjoy ?" 8 78); then
    reboot
else
    exit 0
fi

