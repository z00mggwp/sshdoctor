#!/bin/sh
# Breaks a real SSH server in many ways. Each time the login has to fail, and sshdoctor has to say why.
# Makes a user and changes system files, so run it only in a container.
set -eu
[ -f /.dockerenv ] || [ -f /run/.containerenv ] || { echo 'Only in a container'; exit 2; }
doctor=$(realpath "$(dirname "$0")/../sshdoctor")
work=$(mktemp -d)
chmod 755 "$work"
conf=$work/sshd_config
failed=0
sshd=$(command -v sshd || echo /usr/sbin/sshd)

useradd -m -s /bin/sh tester 2> /dev/null || adduser -D -s /bin/sh tester
# A locked password would also stop the login where PAM is not used
sed -i 's/^tester:[^:]*:/tester:*:/' /etc/shadow
home=/home/tester
ssh-keygen -q -t ed25519 -N '' -f "$work/key"
ssh-keygen -q -t ed25519 -N '' -f "$work/other"
ssh-keygen -q -t ed25519 -N '' -f "$work/host"
mkdir -p /run/sshd

reset() {
    printf 'Port 2222\nListenAddress 127.0.0.1\nHostKey %s\nPidFile %s\nPasswordAuthentication no\n' "$work/host" "$work/pid" > "$conf"
    sed -i 's|^\(tester:.*:\)[^:]*$|\1/bin/sh|' /etc/passwd
    rm -rf "$home/.ssh"
    chown tester:tester "$home"; chmod 755 "$home"
    mkdir "$home/.ssh"
    cp "$work/key.pub" "$home/.ssh/authorized_keys"
    chown -R tester "$home/.ssh"; chmod 700 "$home/.ssh"; chmod 600 "$home/.ssh/authorized_keys"
}
login() {
    "$sshd" -f "$conf" -E "$work/log" 2> /dev/null || return 1
    sleep 0.3
    code=0
    ssh -F none -i "$work/key" -o IdentitiesOnly=yes -o BatchMode=yes -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o LogLevel=ERROR \
        -p 2222 tester@127.0.0.1 true 2> /dev/null || code=$?
    kill "$(cat "$work/pid")"
    sleep 0.2
    return $code
}
fail() { echo "FAIL  $1"; echo "$out"; tail -n 5 "$work/log"; failed=$((failed + 1)); }
# broken NAME TEXT: the login fails, and the doctor says TEXT
broken() {
    out=''
    if login; then fail "$1: the login works, so this is not broken"; return; fi
    code=0
    out=$(sh "$doctor" tester --config "$conf" --key "$work/key.pub" 2>&1) || code=$?
    if [ $code = 1 ] && echo "$out" | grep -q "PROBLEM.*$2"; then echo "ok    $1"; else fail "$1 (exit code $code, wanted: $2)"; fi
}

reset
login || { echo 'FAIL  the login does not work at the start'; tail "$work/log"; exit 1; }
if out=$(sh "$doctor" tester --config "$conf" --key "$work/key.pub" 2>&1) && echo "$out" | grep -q 'your key is there'; then echo 'ok    nothing is wrong'; else fail 'nothing is wrong'; fi

chgrp bin "$home"; chmod g+w "$home"; broken 'home folder of a group' 'others can write to /home/tester (775)'
reset; chmod 777 "$home/.ssh"; broken '.ssh for everybody' 'others can write to /home/tester/.ssh (777)'
reset; chmod 666 "$home/.ssh/authorized_keys"; broken 'key file for everybody' 'others can write to .*authorized_keys (666)'
reset; chown -R nobody "$home/.ssh"; broken 'wrong owner' 'belongs to nobody, not to tester'
reset; chown root "$home/.ssh/authorized_keys"; broken 'not readable' 'tester cannot read'
reset; rm "$home/.ssh/authorized_keys"; broken 'no file' 'there is no key for tester'
reset; cp "$work/other.pub" "$home/.ssh/authorized_keys"; broken 'another key' 'your key is not one of them'
reset; fold -w 40 "$work/key.pub" > "$home/.ssh/authorized_keys"; broken 'cut into lines' 'line 1'
reset; cut -c 1-60 "$work/key.pub" > "$home/.ssh/authorized_keys"; broken 'half a key' 'line 1 has a damaged key'
reset; cp "$work/key" "$home/.ssh/authorized_keys"; broken 'the private key' 'has a private key in it'
reset; ssh-keygen -e -f "$work/key.pub" > "$home/.ssh/authorized_keys"; broken 'format of PuTTY' 'format of PuTTY'
reset; echo 'PubkeyAuthentication no' >> "$conf"; broken 'keys off' 'keys are turned off'
reset; echo 'AllowUsers admin deploy@10.0.0.1' >> "$conf"; broken 'AllowUsers' 'only these users may log in'
reset; echo 'DenyUsers test*' >> "$conf"; broken 'DenyUsers' 'is in DenyUsers'
reset; echo 'AllowGroups wheel' >> "$conf"; broken 'AllowGroups' 'only these groups may log in'
reset; echo 'DenyGroups tester' >> "$conf"; broken 'DenyGroups' 'is in DenyGroups'
reset; echo 'AuthorizedKeysFile /etc/keys/%u' >> "$conf"; broken 'another place' 'there is no key for tester'
reset; echo 'PubkeyAcceptedAlgorithms rsa-sha2-512' >> "$conf"; broken 'type of the key' 'does not accept keys of the type ssh-ed25519'
reset; echo 'AuthenticationMethods password' >> "$conf"; sed -i 's/PasswordAuthentication no/PasswordAuthentication yes/' "$conf"; broken 'only passwords' 'wants something else than a key'
reset; echo 'Nonsense yes' >> "$conf"; broken 'settings with a mistake' 'does not accept its own settings'
reset; sed -i 's|^\(tester:.*:\)[^:]*$|\1/bin/missing|' /etc/passwd; broken 'no such shell' 'the shell of tester does not exist'

# These look odd, and still work
works() {
    out=''
    login || { fail "$1: the login fails"; return; }
    if out=$(sh "$doctor" tester --config "$conf" --key "$work/key.pub" 2>&1); then echo "ok    $1"; else fail "$1: a false alarm"; fi
}
reset; sed -i 's/$/\r/' "$home/.ssh/authorized_keys"; works 'line endings of Windows'
reset; { echo '# mine'; echo; printf 'no-pty,command="echo a b" '; cat "$work/key.pub"; } > "$home/.ssh/authorized_keys"; works 'comments and options'
reset; printf %s "$(cat "$work/key.pub")" > "$home/.ssh/authorized_keys"; works 'no line end'
if [ -f /etc/debian_version ]; then reset; chown -R tester:tester "$home/.ssh"; chmod 775 "$home" "$home/.ssh"; works 'the own group on Debian'; fi
reset; echo 'AllowUsers admin test?r@127.0.0.1' >> "$conf"; works 'AllowUsers with a pattern'
reset; echo 'StrictModes no' >> "$conf"; chmod 777 "$home"; works 'StrictModes off'
reset; mkdir -p /etc/keys; cp "$work/key.pub" /etc/keys/tester; chmod 755 /etc/keys; chmod 644 /etc/keys/tester; rm -r "$home/.ssh"
echo 'AuthorizedKeysFile .ssh/authorized_keys /etc/keys/%u' >> "$conf"; works 'keys in /etc'

for wrong in 'nobody-here' '--nope' 'tester --key' 'tester --key /etc/hostname' "tester --key $work/key" ''; do
    code=0
    # shellcheck disable=SC2086 # several words
    out=$(sh "$doctor" $wrong 2>&1) || code=$?
    if [ $code = 2 ]; then echo "ok    wrong use: '$wrong'"; else fail "wrong use: '$wrong' gave $code"; fi
done
before=$(find "$home" /etc/keys -exec stat -c '%n %a %u %Y' {} + | sort)
sh "$doctor" tester --config "$conf" > /dev/null || true
[ "$before" = "$(find "$home" /etc/keys -exec stat -c '%n %a %u %Y' {} + | sort)" ] && echo 'ok    it changes nothing' || fail 'it changes nothing'
rm -rf "$work"
[ $failed = 0 ] || { echo "$failed failed"; exit 1; }
echo 'all tests passed'
