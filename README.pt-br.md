# patchcat 👄

Decodifica, rebuilda, faz zipalign e assina um APK de uma vez, pra facilitar a vida do caba. Cria a keystore de debug sozinho. Feito pra patch de smali / repack em APK (Android application package).

[English](README.md) · **Português**

## O que precisa
- `apktool`: no `$PATH`, ou aponta `$APKTOOL` pra um `apktool.jar`
- build-tools do Android (`zipalign`, `apksigner`): no `$PATH`, ou via `$ANDROID_HOME` / `$ANDROID_SDK_ROOT`
- Um JDK (`java`, `keytool`)

## Usando
```sh
./patchcat.sh decode app.apk      # -> app/              aí você mexe no smali
./patchcat.sh build  app          # -> app-patched.apk   build + align + assina
./patchcat.sh build  app out.apk  # nome de saída custom
```
A assinatura não bate com a original, então troca:
```sh
adb uninstall <pacote> && adb install app-patched.apk
```

## Ajustes (env vars, tudo opcional)
| Var | Padrão | O que é |
|-----|--------|---------|
| `$APKTOOL` | `apktool` no `$PATH` | o comando `apktool`, ou caminho pro `apktool.jar` |
| `$ANDROID_HOME` / `$ANDROID_SDK_ROOT` | autodetectado | SDK do Android, pra achar `zipalign`/`apksigner` |
| `$PATCHCAT_KEYSTORE` | `./patchcat.keystore` | keystore de assinatura |
| `$PATCHCAT_KEYSTORE_PASS` | `android` | senha do store/chave |
| `$PATCHCAT_KEYSTORE_ALIAS` | `patchcat` | alias da chave |

Na primeira vez que ele não achar o apktool ou o SDK, ele só pergunta, e guarda a resposta num
`.env` do lado do script, pra não ficar exportando coisa toda vez. `patchcat.sh config` mostra o que ele salvou. 👍

## A keystore
Chave de debug descartável, criada onde roda o comando (nunca no `$HOME`) e reaproveitada pros
rebuilds manterem a mesma assinatura.

## Aviso
Roda na minha máquina = ❤️ eu posso mexer :)

Roda no servidor de fora = 🫪 Pode não dog :(
