
#!/usr/bin/env bash

set -e
set -o pipefail

# NovaNav Browser Installer
# Licensed under BSD 3-Clause

PKGVER="0.1.11"
PKGNAME="novanav"

BIN_DIR="/usr/local/bin"
ICON_DIR="/usr/share/pixmaps"
DESKTOP_DIR="/usr/share/applications"

PYTHON_BIN="python3"
WORK_DIR=""

welcome() {
    echo "
    ╔════════════════════════════════════════════╗
    ║                                            ║
    ║   ~ NovaNav Browser ~                      ║
    ║                                            ║
    ║   Developed with ❤️ by                     ║
    ║   Felipe Alfonso González L.               ║
    ║   Computer Science Engineer                ║
    ║   Chile                                    ║
    ║                                            ║
    ║   Contact: f.alfonso@res-ear.ch             ║
    ║   Licensed under BSD 3-Clause              ║
    ║   GitHub: github.com/felipealfonsog         ║
    ║                                            ║
    ╚════════════════════════════════════════════╝
    "

    echo "Welcome to the NovaNav Browser - Bash Installer!"
    echo "------------------------------------------------------------"
}

info() {
    printf '\033[1;34m[INFO]\033[0m %s\n' "$*"
}

success() {
    printf '\033[1;32m[OK]\033[0m %s\n' "$*"
}

warning() {
    printf '\033[1;33m[WARNING]\033[0m %s\n' "$*"
}

error() {
    printf '\033[1;31m[ERROR]\033[0m %s\n' "$*" >&2
}

check_root() {
    if [[ "$EUID" -eq 0 ]]; then
        error "Do not run this installer as root."
        error "The installer will request sudo privileges when needed."
        exit 1
    fi
}

check_execute_permission() {
    if [[ ! -x "$0" ]]; then
        warning "The installer does not have execute permission."

        read -r -p "Grant execute permission? [Y/n]: " answer

        case "${answer:-Y}" in
            [Yy]|[Yy][Ee][Ss])
                chmod +x "$0"
                ;;
            *)
                error "Installation cancelled."
                exit 1
                ;;
        esac
    fi
}

check_homebrew_installation_macOS() {
    if command -v brew &>/dev/null; then
        return 0
    fi

    warning "Homebrew is not installed."

    read -r -p "Install Homebrew? [Y/n]: " answer

    case "${answer:-Y}" in
        [Yy]|[Yy][Ee][Ss])
            /bin/bash -c "$(curl -fsSL \
                https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"

            if [[ -x /opt/homebrew/bin/brew ]]; then
                eval "$(/opt/homebrew/bin/brew shellenv)"
            elif [[ -x /usr/local/bin/brew ]]; then
                eval "$(/usr/local/bin/brew shellenv)"
            fi

            if ! command -v brew &>/dev/null; then
                error "Homebrew installation failed."
                exit 1
            fi
            ;;
        *)
            error "Installation cancelled."
            exit 1
            ;;
    esac
}

# ------------------------------------------------------------
# Arch Linux / BlackArch libvpx ABI compatibility fix
# ------------------------------------------------------------

fix_libvpx_arch() {
    local qt_library="/usr/lib/libQt5WebEngineCore.so.5"
    local aur_helper=""
    local compatibility_package="libvpx1.15"
    local dependencies=""

    info "Checking QtWebEngine shared library dependencies..."

    if [[ ! -f "$qt_library" ]]; then
        error "QtWebEngine shared library was not found."
        return 1
    fi

    dependencies="$(ldd "$qt_library" 2>&1)"

    if ! grep -Eq \
        'libvpx\.so\.11[[:space:]]*=>[[:space:]]*not found' \
        <<< "$dependencies"; then

        success "No libvpx.so.11 compatibility fix required."
        return 0
    fi

    warning "Missing shared library: libvpx.so.11"
    warning "Detected a QtWebEngine/libvpx ABI incompatibility."

    info "Installing legacy libvpx compatibility library..."

    if command -v yay &>/dev/null; then
        aur_helper="yay"
    elif command -v paru &>/dev/null; then
        aur_helper="paru"
    fi

    if [[ -n "$aur_helper" ]]; then
        info "Using AUR helper: $aur_helper"

        "$aur_helper" -S --needed "$compatibility_package"
    else
        warning "No supported AUR helper was found."
        info "Building the compatibility package manually."

        install_libvpx_from_aur
    fi

    info "Verifying libvpx compatibility fix..."

    dependencies="$(ldd "$qt_library" 2>&1)"

    if grep -Eq \
        'libvpx\.so\.11[[:space:]]*=>[[:space:]]*not found' \
        <<< "$dependencies"; then

        error "The libvpx compatibility fix failed."
        return 1
    fi

    success "libvpx.so.11 compatibility issue resolved."
}

install_libvpx_from_aur() {
    local build_dir

    sudo pacman -S --needed base-devel git

    build_dir="$(mktemp -d "${WORK_DIR}/libvpx-build.XXXXXX")"

    git clone \
        https://aur.archlinux.org/libvpx1.15.git \
        "$build_dir"

    info "Review the AUR PKGBUILD before building."

    cat "${build_dir}/PKGBUILD"

    read -r -p "Build and install this package? [y/N]: " answer

    case "${answer:-N}" in
        [Yy]|[Yy][Ee][Ss])
            (
                cd "$build_dir"
                makepkg -si
            )
            ;;
        *)
            error "Compatibility package installation cancelled."
            return 1
            ;;
    esac
}

# ------------------------------------------------------------
# Linux dependencies
# ------------------------------------------------------------

install_dependencies_arch() {
    local packages=(
        "python"
        "python-pyqt5"
        "python-pyqt5-sip"
        "python-pyqt5-webengine"
        "qt5-base"
        "qt5-webengine"
        "libvpx"
        "wget"
    )

    local missing_packages=()

    info "Detected Arch Linux or Arch-based distribution."

    for pkg in "${packages[@]}"; do
        if ! pacman -Q "$pkg" &>/dev/null; then
            missing_packages+=("$pkg")
        fi
    done

    if [[ ${#missing_packages[@]} -gt 0 ]]; then
        info "Missing packages: ${missing_packages[*]}"

        sudo pacman -Syu --needed "${missing_packages[@]}"
    else
        success "All required Arch Linux packages are installed."
    fi

    # Apply ABI compatibility fix only when required.
    fix_libvpx_arch

    PYTHON_BIN="/usr/bin/python3"
}

install_dependencies_debian() {
    local packages=(
        "python3"
        "python3-pyqt5"
        "python3-pyqt5.qtwebengine"
        "wget"
    )

    local missing_packages=()

    info "Detected Debian-based Linux distribution."

    for pkg in "${packages[@]}"; do
        if [[ "$(dpkg-query -W -f='${Status}' "$pkg" 2>/dev/null)" \
            != "install ok installed" ]]; then

            missing_packages+=("$pkg")
        fi
    done

    if [[ ${#missing_packages[@]} -gt 0 ]]; then
        info "Missing packages: ${missing_packages[*]}"

        sudo apt-get update
        sudo apt-get install "${missing_packages[@]}"
    else
        success "All required Debian packages are installed."
    fi

    PYTHON_BIN="/usr/bin/python3"
}

install_dependencies_linux() {
    if [[ -f /etc/arch-release ]]; then
        install_dependencies_arch

    elif [[ -f /etc/debian_version ]]; then
        install_dependencies_debian

    else
        error "Unsupported Linux distribution."
        error "Please install Python, PyQt5 and PyQtWebEngine manually."
        exit 1
    fi
}

# ------------------------------------------------------------
# macOS dependencies
# ------------------------------------------------------------

install_dependencies_macOS() {
    check_homebrew_installation_macOS

    info "Installing macOS dependencies..."

    brew install python

    local venv_dir="${HOME}/.local/share/novanav/venv"

    mkdir -p "$(dirname "$venv_dir")"

    "$(brew --prefix)/bin/python3" -m venv "$venv_dir"

    "${venv_dir}/bin/python" -m pip install --upgrade pip

    "${venv_dir}/bin/python" -m pip install \
        PyQt5 \
        PyQtWebEngine

    PYTHON_BIN="${venv_dir}/bin/python"

    success "macOS dependencies installed."
}

# ------------------------------------------------------------
# Dependency validation
# ------------------------------------------------------------

validate_dependencies() {
    info "Validating Python and QtWebEngine dependencies..."

    if ! "$PYTHON_BIN" -c '
from PyQt5.QtWebEngineWidgets import (
    QWebEngineView,
    QWebEngineProfile,
    QWebEngineSettings
)
'; then
        error "PyQt5/QtWebEngine dependency validation failed."
        exit 1
    fi

    success "Python and QtWebEngine dependencies validated."
}

# ------------------------------------------------------------
# Download and installation
# ------------------------------------------------------------

download_install() {
    local url="https://github.com/felipealfonsog/NovaNav/archive/refs/tags/v.${PKGVER}.tar.gz"

    local filename="${WORK_DIR}/v.${PKGVER}.tar.gz"
    local src_dir="${WORK_DIR}/NovaNav-v.${PKGVER}"
    local wrapper="${WORK_DIR}/novanav"

    info "Downloading NovaNav ${PKGVER}..."

    if command -v wget &>/dev/null; then
        wget -O "$filename" "$url"
    else
        curl -fL "$url" -o "$filename"
    fi

    info "Extracting source files..."

    tar -xf "$filename" -C "$WORK_DIR"

    if [[ ! -f "${src_dir}/src/python/novanav.py" ]]; then
        error "NovaNav Python source file was not found."
        exit 1
    fi

    info "Installing NovaNav Python application..."

    sudo install -Dm755 \
        "${src_dir}/src/python/novanav.py" \
        "${BIN_DIR}/novanav.py"

    info "Creating executable launcher..."

    printf '#!/usr/bin/env bash\nexec %q /usr/local/bin/novanav.py "$@"\n' \
        "$PYTHON_BIN" > "$wrapper"

    sudo install -Dm755 \
        "$wrapper" \
        "${BIN_DIR}/novanav"

    if [[ "$(uname -s)" == "Linux" ]]; then
        info "Installing application icon..."

        sudo install -Dm644 \
            "${src_dir}/src/nnav-iconlogo.png" \
            "${ICON_DIR}/novanav.png"

        info "Installing desktop launcher..."

        sudo install -Dm644 \
            "${src_dir}/src/novanav.desktop" \
            "${DESKTOP_DIR}/novanav.desktop"

        if command -v update-desktop-database &>/dev/null; then
            sudo update-desktop-database "$DESKTOP_DIR" || true
        fi
    fi

    success "NovaNav installed successfully."
}

# ------------------------------------------------------------
# PATH configuration
# ------------------------------------------------------------

configure_path() {
    if [[ ":${PATH}:" == *":${BIN_DIR}:"* ]]; then
        return 0
    fi

    local shell_config

    case "$(basename "${SHELL:-bash}")" in
        zsh)
            shell_config="${HOME}/.zshrc"
            ;;
        bash)
            if [[ "$(uname -s)" == "Darwin" ]]; then
                shell_config="${HOME}/.bash_profile"
            else
                shell_config="${HOME}/.bashrc"
            fi
            ;;
        *)
            warning "Add ${BIN_DIR} to your shell PATH manually."
            return 0
            ;;
    esac

    touch "$shell_config"

    local path_entry='export PATH="/usr/local/bin:$PATH"'

    if ! grep -Fxq "$path_entry" "$shell_config"; then
        printf '\n%s\n' "$path_entry" >> "$shell_config"
    fi

    export PATH="${BIN_DIR}:${PATH}"

    success "PATH configured."
    info "Open a new terminal to apply persistent PATH changes."
}

# ------------------------------------------------------------
# Safe cleanup
# ------------------------------------------------------------

cleanup() {
    if [[ -n "${WORK_DIR:-}" && -d "$WORK_DIR" ]]; then
        rm -rf -- "$WORK_DIR"
    fi
}

# ------------------------------------------------------------
# Main installer
# ------------------------------------------------------------

main() {
    welcome

    check_root
    check_execute_permission

    WORK_DIR="$(mktemp -d "${TMPDIR:-/tmp}/novanav.XXXXXX")"

    trap cleanup EXIT
    trap 'exit 130' INT
    trap 'exit 143' TERM

    case "$(uname -s)" in
        Darwin)
            install_dependencies_macOS
            ;;
        Linux)
            install_dependencies_linux
            ;;
        *)
            error "Unsupported operating system."
            exit 1
            ;;
    esac

    validate_dependencies
    download_install
    configure_path

    echo
    echo "------------------------------------------------------------"

    success "NovaNav Browser ${PKGVER} installation completed."

    echo
    echo "Launch NovaNav using:"
    echo
    echo "    novanav"
    echo

    if [[ "$(uname -s)" == "Linux" ]]; then
        echo "NovaNav is also available from your application menu."
    fi

    echo "------------------------------------------------------------"
}

main "$@"
