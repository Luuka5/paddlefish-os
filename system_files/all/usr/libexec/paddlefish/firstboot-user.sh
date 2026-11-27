ensure_user() {
    user=$(awk -F: '$3 >= 1000 && $3 < 60000 { print $1; exit }' /etc/passwd 2>/dev/null || true)

    if [ -n "$user" ]; then
        PADDLEFISH_USER="$user"
        return 0
    fi

    printf '\nWelcome to Paddlefish OS.\n'
    printf 'No user account exists yet. Create one now.\n\n'

    while :; do
        printf 'Username: '
        read -r user || exit 1
        case "$user" in
            '' | *[!a-z0-9_-]* | [0-9]* | -* | _*)
                echo "Invalid username (lowercase letters, digits, '_' and '-' only)."
                ;;
            *) break ;;
        esac
    done

    while :; do
        printf 'Password (blank to use SSH key only): '
        if read -rs pw; then printf '\n'; else exit 1; fi
        if [ -n "$pw" ]; then
            printf 'Repeat password: '
            if read -rs pw2; then printf '\n'; else exit 1; fi
            if [ "$pw" != "$pw2" ]; then
                echo "Passwords do not match."
                continue
            fi
        fi

        while :; do
            printf 'SSH public key (blank to skip): '
            read -r key || exit 1
            if [ -z "$key" ]; then
                break
            fi
            case "$key" in
                ssh-* | ecdsa-* | sk-ssh-* | sk-ecdsa-*) break ;;
                *) echo "Invalid SSH public key." ;;
            esac
        done

        if [ -n "$pw" ] || [ -n "$key" ]; then
            break
        fi
        echo "Provide a password or an SSH public key."
    done

    useradd --create-home --groups wheel --shell /usr/bin/fish "$user"

    if [ -n "$pw" ]; then
        printf '%s:%s\n' "$user" "$pw" | chpasswd
    else
        passwd -l "$user" >/dev/null
        printf '%s ALL=(ALL) NOPASSWD: ALL\n' "$user" > "/etc/sudoers.d/50-paddlefish-$user"
        chmod 0440 "/etc/sudoers.d/50-paddlefish-$user"
        visudo -cf "/etc/sudoers.d/50-paddlefish-$user" >/dev/null
    fi

    if [ -n "$key" ]; then
        install -d -m 0700 -o "$user" -g "$user" "/home/$user/.ssh"
        printf '%s\n' "$key" > "/home/$user/.ssh/authorized_keys"
        chown "$user:$user" "/home/$user/.ssh/authorized_keys"
        chmod 0600 "/home/$user/.ssh/authorized_keys"
    fi

    chown -R "$user:" "/home/$user"
    restorecon -R "/home/$user"

    PADDLEFISH_USER="$user"
    echo
    echo "Account '$user' created."
}

finish_firstboot() {
    mkdir -p /var/lib/paddlefish
    : > /var/lib/paddlefish/firstboot.done
}
