# Keep the Mac's screen permission across updates

macOS remembers the Screen Recording permission for the signature of an app. Without a certificate, every build has a signature of its own, so people have to give the permission again after each update. If every release is signed with the same certificate, the permission stays. The certificate can be one you make yourself. It costs nothing.

It doesn't replace Apple's paid signature. macOS still blocks a downloaded copy until someone chooses **Open Anyway**, also after an update.

## Make the certificate once

On a Mac, or in Git Bash on Windows with OpenSSL 3, in an empty folder outside the repository. Choose a long password when `openssl` asks for one. In Git Bash, put `MSYS_NO_PATHCONV=1` in front of the first command.

```sh
openssl req -x509 -newkey rsa:2048 -nodes -days 7300 -subj "/CN=Bloodsnap" -keyout key.pem -out cert.pem \
  -addext "keyUsage=critical,digitalSignature" -addext "extendedKeyUsage=critical,codeSigning"
openssl pkcs12 -export -inkey key.pem -in cert.pem -out bloodsnap.p12 \
  -keypbe PBE-SHA1-3DES -certpbe PBE-SHA1-3DES -macalg sha1
openssl base64 -A -in bloodsnap.p12 -out bloodsnap.txt
```

The older encryption in the second command is the one that macOS can import.

## Give it to CI

```sh
gh secret set MACOS_CERTIFICATE < bloodsnap.txt
gh secret set MACOS_CERTIFICATE_PASSWORD
```

The second command asks for the password. From then on, `tools/macos/package.sh` signs with the certificate on `master` and on pull requests from this repository. Pull requests from forks get no secrets, so they are signed ad hoc, as before.

## Keep it safe

- Store `bloodsnap.p12` and its password in a password manager, then delete the folder. If you lose them, everyone has to give the permission once more.
- Whoever has both can sign an app that macOS takes for Bloodsnap, with its permission to see the screen. If they leak, make a new certificate.
- The first release with the certificate asks for the permission one last time.

## Check a build

```sh
codesign -d -r- dist/Bloodsnap.app
```

It should name `certificate leaf` or `certificate root` with the same number for every build. If it shows `cdhash`, the build is signed ad hoc.
