# Fish completions for paddlefish-dev.

function __paddlefish_dev_tokens
    set -l tokens (commandline -opc)
    if test (count $tokens) -gt 0
        set -e tokens[1]
    end
    for token in $tokens
        echo $token
    end
end

function __paddlefish_dev_dir_arg
    set -l tokens (__paddlefish_dev_tokens)
    set -l i 1
    while test $i -le (count $tokens)
        switch "$tokens[$i]"
            case '--dir'
                set -l j (math $i + 1)
                if test $j -le (count $tokens)
                    echo $tokens[$j]
                end
                return
            case '--dir=*'
                string replace -- '--dir=' '' $tokens[$i]
                return
        end
        set i (math $i + 1)
    end
end

function __paddlefish_dev_profile_candidates
    set -l dir (__paddlefish_dev_dir_arg)
    if test -n "$dir"
        command paddlefish-dev --complete-profiles --dir="$dir" 2>/dev/null
    else
        command paddlefish-dev --complete-profiles 2>/dev/null
    end
end

function __paddlefish_dev_profile_values
    __paddlefish_dev_profile_candidates | string replace --regex '^--profile=' ''
end

function __paddlefish_dev_can_profile
    set -l tokens (__paddlefish_dev_tokens)
    for token in $tokens
        switch "$token"
            case '--'
                return 1
            case '--gui' '--gpu' '--gpu=*' '--podman' '--mount-vcs-config' '--net' '--net=*' '-p' '--publish' '--publish=*' '--profile' '--profile=*'
                return 1
        end
    end
    return 0
end

complete -c paddlefish-dev -f

complete -c paddlefish-dev -s h -l help -d 'Show this help'
complete -c paddlefish-dev -l dir -r -f -a '(__fish_complete_directories)' -d 'Project directory'
complete -c paddlefish-dev -l profile -r -f -k -a '(__paddlefish_dev_profile_values)' -d 'Reuse a saved container kind'
complete -c paddlefish-dev -l gui -d 'Share the host Wayland/X11 session'
complete -c paddlefish-dev -l gpu -r -f -a 'amd nvidia' -d 'GPU support'
complete -c paddlefish-dev -s p -l publish -r -f -d 'Publish container port'
complete -c paddlefish-dev -l net -r -f -a 'host' -d 'Network mode'
complete -c paddlefish-dev -l podman -d 'Start podman sidecar'
complete -c paddlefish-dev -l mount-vcs-config -d 'Mount host jj and git config read-only'
complete -c paddlefish-dev -l local -d 'Build the image from source'
complete -c paddlefish-dev -l build -d 'Rebuild the image from source'
complete -c paddlefish-dev -l recreate -d 'Recreate the container'
complete -c paddlefish-dev -l clean -d 'Remove this project container'
complete -c paddlefish-dev -l clean-cache -d 'Remove shared caches'
complete -c paddlefish-dev -l keep -d 'Leave the container running after exit'

complete -c paddlefish-dev -f -k -a '(__paddlefish_dev_profile_candidates)' -n '__paddlefish_dev_can_profile' -d 'Reuse a saved container kind'
