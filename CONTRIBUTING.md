# Contributing

- One POSIX shell script without other files. It must run with `dash`, `bash` and the `sh` of Alpine.
- It must never change anything on the server.
- A new check needs a `broken` line in `tests/test.sh`, which proves that the login fails. If something looks wrong but works, add a `works` line.

Run the tests in a container:

```sh
docker run --rm -v "$PWD:/s:ro" debian:13 sh -c \
  'apt-get update && apt-get install -y openssh-server openssh-client && sh /s/tests/test.sh'
```

Do not put real addresses or user names in issues. A public key is not secret, but its comment often has your name in it.
