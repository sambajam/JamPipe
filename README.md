# JamPipe

Aplicativo feito em Flutter para assistir a vídeos do YouTube sem anúncios, sem
login e sem rastreamento. No Android, a busca e as abas da tela inicial usam o
**NewPipe Extractor v0.27.2** dentro do próprio aparelho; a extração dos vídeos
usa o extrator em Dart. No iPhone, um extrator equivalente em Dart fala com a
mesma API do YouTube.

> **Saídas do build:** Android gera **APK**; iPhone gera **IPA sem assinatura**
> (`JamPipe-1.0.0-unsigned.ipa`). O `.ipa` só é gerado em macOS com Xcode, por
> isso quem o monta é o GitHub Actions (runner `macos-latest`). Nesta máquina
> Linux só sai o APK. O IPA **não é criptografado** (sem FairPlay) e **não é
> assinado**: para instalar num iPhone comum ele precisa ser reassinado depois
> (veja a seção 6.1). O código também não tem anúncios, SDK de propaganda ou
> paywall. A licença é GPLv3 por causa do NewPipe Extractor.
>
> **Onde baixar o `.ipa`:** abra **Releases** no GitHub e baixe
> `JamPipe-1.0.0-unsigned.ipa`. O artifact `JamPipe-1.0.0-ios` do Actions é um
> `.zip` que contém esse mesmo `.ipa` (o GitHub sempre entrega artifacts em
> `.zip`). O workflow cria ou atualiza a Release tanto no push de tag quanto no
> **Run workflow** manual.

## O que o app faz

- Tela inicial com abas: **Ao vivo**, **Podcasts**, **News**, **IT**, **Música**, **Geopolítica** e **Arte**. Cada aba é uma busca por tema no YouTube e a lista rola sem limite: carrega mais vídeos enquanto houver conteúdo.
- A busca também carrega mais páginas ao rolar e o campo cresce ao ser tocado, para mostrar o texto inteiro.
- Ícone de configurações no canto superior direito: escolha o idioma do aplicativo (**Português** ou **English**) e filtre o conteúdo por **região**, **idioma do conteúdo**, **gênero** e **ano**. As preferências ficam salvas no aparelho.
- Busca somente de vídeos, com miniatura, canal, duração, visualizações e data.
- Player em tela cheia (paisagem) com play/pause, barra de progresso e troca de qualidade.
- Reprodução por HLS adaptativo (padrão atual do YouTube) ou por formatos progressivos MP4/WebM. Quando há mais de um formato, a qualidade pode ser trocada na tela do vídeo.
- Descrição do vídeo, dados do canal e lista de próximos vídeos.
- Interface em português ou inglês (escolha nas configurações), tema escuro.
- Permissões no manifesto final: `INTERNET` (pedida pelo JamPipe), `ACCESS_NETWORK_STATE` e `WAKE_LOCK` (adicionadas pelo player de mídia) e uma permissão interna de assinatura do AndroidX. Nenhuma acessa localização, contatos, câmera ou arquivos. Sem anúncios, analytics, login ou armazenamento de dados.

### Limites desta versão

- Não baixa vídeos para o celular.
- Não toca em janela flutuante. O áudio continua tocando em segundo plano e depois de fechar a janela do player: a reprodução fica em uma sessão global (`lib/services/playback_session.dart`), não na tela. Ao voltar para a tela inicial aparece um mini player para pausar, fechar ou reabrir o vídeo. Com a tela apagada e com o app minimizado também continua: no Android, o serviço em primeiro plano mostra "Tocando em segundo plano" e o motor do Flutter fica guardado no processo, com wake lock; no iPhone, `UIBackgroundModes audio` e a sessão de áudio `playback` é ativada pelo canal nativo `setAwake` quando o vídeo começa. No iPhone, se você remover o app da lista de apps abertos, o vídeo para. No Android, se o sistema forçar o encerramento do app, o vídeo pausa. O player usa `VideoPlayerOptions(allowBackgroundPlayback: true)`; sem essa opção o `video_player` pausa o vídeo ao ir para segundo plano.
- Não faz login, não acessa inscrições e não salva histórico/favoritos.
- Não abre links do YouTube recebidos de outros apps.
- Se o YouTube bloquear o pedido ("confirme que você não é um robô"), o app
  mostra um aviso. Tente de novo alguns minutos depois ou troque de rede
  (Wi-Fi ou dados móveis).
- Na extração testada, o YouTube entregou apenas HLS adaptativo (um único formato
  com várias qualidades internas). Nesse caso a qualidade é automática e a seção
  "Qualidade" não aparece. Se o Extractor devolver MP4/WebM progressivos, eles
  aparecem na seção "Qualidade".
- No iOS, o vídeo é extraído como MP4 progressivo 360p (clientes ANDROID_VR ou
  ANDROID) ou HLS adaptativo (clientes IOS ou VISIONOS); a qualidade pode ser
  menor que no Android, que recebe HLS adaptativo.

## Como funciona

```
Android:
Flutter (Dart)                     Android nativo (Kotlin)
┌──────────────────────┐  canal   ┌──────────────────────────────┐
│ Telas e player       │ ───────► │ MainActivity                 │
│ lib/services/        │  método  │   └─ NewPipeGateway          │
│ newpipe_api.dart     │ ◄─────── │        ├─ NewPipe Extractor  │
└──────────────────────┘  mapa    │        └─ OkHttp             │
                                   └──────────────────────────────┘
                                              │
                                              ▼
                                        YouTube (https)

iOS (veja lib/services/youtube_web.dart):
Flutter (Dart) ── HTTPS (InnerTube) ──► YouTube ──► MP4/HLS direto no AVPlayer
```

- **Interface:** Flutter 3.50.4 / Dart 3.14.4, pacote `material_ui` e `video_player`.
- **Extração no Android:** `com.github.teamnewpipe:NewPipeExtractor:v0.27.2` (JitPack).
- **Extração do vídeo:** `lib/services/youtube_web.dart` faz em Dart as mesmas
  chamadas internas do YouTube que o NewPipe usa (InnerTube). A busca e as abas
  usam o cliente WEB no iOS e o NewPipe nativo no Android, ambos com paginação
  (rolagem infinita); o vídeo
  tenta os clientes ANDROID_VR, ANDROID, IOS e VISIONOS, primeiro pela rede do
  aparelho e depois só por IPv4 (o bloqueio de robô costuma valer só para um
  endereço ou família de endereços). Não há servidor do JamPipe.
- **Player:** ExoPlayer no Android e AVPlayer no iOS, por meio do `video_player`.
  O vídeo toca direto na URL extraída; nada passa por um servidor do JamPipe.
- **Comunicação no Android:** `MethodChannel("com.jampipe.app/newpipe")` com os
  métodos `home`, `search` e `extract`. A rede roda fora da thread principal.
  O canal `com.jampipe.app/settings` lê e grava as preferências no
  `SharedPreferences` (e no `NSUserDefaults` no iPhone).
- **Filtros:** região e idioma do conteúdo vão no contexto dos pedidos ao
  YouTube (e o `Gateway.kt` reinicializa o NewPipe Extractor com o idioma/região
  escolhidos). Gênero e ano entram como palavras na consulta, porque o YouTube
  não tem filtro direto por gênero ou por um ano específico.

Arquivos principais:

| Arquivo | Função |
| --- | --- |
| `lib/main.dart` | Inicializa o app, preferências, tema e orientação retrato. |
| `lib/screens/home_screen.dart` | Cabeçalho com botão de configurações, busca, abas e lista de vídeos. |
| `lib/screens/settings_screen.dart` | Idioma do app e filtros de região, idioma, gênero e ano. |
| `lib/screens/player_screen.dart` | Player, controles, qualidade, descrição e relacionados. |
| `lib/services/playback_session.dart` | Sessão global de reprodução: mantém o vídeo tocando fora da tela do player. |
| `lib/models/app_settings.dart` | Preferências e filtros de conteúdo. |
| `lib/services/settings_controller.dart` | Lê/salva preferências e avisa as telas. |
| `lib/utils/app_strings.dart` | Textos da interface em português e inglês. |
| `lib/services/newpipe_api.dart` | Escolhe o extrator (Android ou iOS) e traduz os erros. |
| `lib/services/youtube_web.dart` | Extrator do YouTube em Dart, usado no iOS. |
| `android/app/src/main/kotlin/com/jampipe/app/Gateway.kt` | Integração real com o NewPipe Extractor. |
| `android/app/src/main/kotlin/com/jampipe/app/MainActivity.kt` | Tela do Flutter; usa o motor guardado no Application. |
| `android/app/src/main/kotlin/com/jampipe/app/JamPipeApplication.kt` | Cria e guarda o motor do Flutter no processo. |
| `android/app/src/main/kotlin/com/jampipe/app/NewPipeChannel.kt` | Canal do Flutter com o extrator nativo e controle de reprodução. |
| `android/app/src/main/kotlin/com/jampipe/app/PlaybackService.kt` | Serviço em primeiro plano que mantém o vídeo tocando em segundo plano. |
| `android/app/src/main/kotlin/com/jampipe/app/SettingsChannel.kt` | Guarda as preferências no SharedPreferences. |
| `ios/` | Projeto iOS: nome JamPipe, bundle `com.jampipe.app` e ícones. |
| `.github/workflows/release.yml` | Build e release automáticos no GitHub (APK + IPA). |
| `pubspec.yaml` | Versão do app, dependências e nome. |

## 1. Preparar o computador

Versões usadas e testadas neste projeto:

| Ferramenta | Versão |
| --- | --- |
| Flutter | 3.50.4 (canal stable) |
| Dart | 3.14.4 |
| Java (JDK) | 21 |
| Android Gradle Plugin | 9.3.1 (já configurado pelo template) |
| Gradle | 9.5 (wrapper incluído) |
| Android SDK | Platform 36 + Build-Tools 36.1.0/37.0.0 |
| NewPipe Extractor | v0.27.2 |

Neste computador, o Flutter foi instalado em `~/tools/flutter`, o Android SDK em
`~/Android/Sdk` e o JDK 21 em `~/.local/opt/jdk-21`. O comando `keytool` não está
no PATH por padrão; por isso o `bin` do JDK entra no PATH abaixo. Em outro
computador, instale o Flutter e o Android Studio/SDK normalmente e troque os
caminhos pelos seus.

```bash
export JAVA_HOME="$HOME/.local/opt/jdk-21"
export PATH="$HOME/tools/flutter/bin:$JAVA_HOME/bin:$PATH"
export ANDROID_HOME="$HOME/Android/Sdk"
export ANDROID_SDK_ROOT="$HOME/Android/Sdk"
keytool -help | head -2
flutter doctor -v
```

O `flutter doctor` pode reclamar de Chrome, Linux desktop ou Xcode; isso não
impede o build Android. O importante é "Android toolchain" aparecer sem erros.
Para gerar o IPA localmente seria preciso um Mac com Xcode; nesta máquina Linux o
IPA só sai pelo GitHub Actions.
Se faltar licença do Android:

```bash
flutter doctor --android-licenses
```

## 2. Rodar e gerar o APK localmente

Na pasta do projeto:

```bash
export JAVA_HOME="$HOME/.local/opt/jdk-21"
export PATH="$HOME/tools/flutter/bin:$JAVA_HOME/bin:$PATH"
export ANDROID_HOME="$HOME/Android/Sdk"
export ANDROID_SDK_ROOT="$HOME/Android/Sdk"

flutter pub get
flutter analyze
flutter test
flutter build apk --release
```

No primeiro build, o Gradle baixa o NDK 28.2, as dependências do NewPipe Extractor
e o SDK necessário; isso pode levar vários minutos. Os builds seguintes são rápidos.

O APK universal fica em:

```
build/app/outputs/flutter-apk/app-release.apk
```

Para instalar em um aparelho conectado com depuração USB ativa:

```bash
adb devices
adb install -r build/app/outputs/flutter-apk/app-release.apk
```

Também é possível gerar APKs menores por arquitetura:

```bash
flutter build apk --release --split-per-abi
# app-arm64-v8a-release.apk     -> celulares modernos (recomendado)
# app-armeabi-v7a-release.apk   -> celulares antigos de 32 bits
# app-x86_64-release.apk        -> emuladores
```

Sem um keystore configurado, o build de release usa a chave de **debug**. Ele instala
normalmente no seu aparelho, mas cada computador/runner gera uma chave diferente.
Para publicar versões que atualizam por cima da anterior, configure a assinatura
fixa (próximo passo) **antes** de instalar a primeira versão que você quer manter.

## 3. Assinatura fixa (recomendado para releases no GitHub)

O Gradle usa a assinatura de release quando existe `android/key.properties`.
O workflow do GitHub também faz isso, decodificando o keystore de secrets.

### 3.1 Gerar o keystore (uma vez)

```bash
export JAVA_HOME="$HOME/.local/opt/jdk-21"
export PATH="$JAVA_HOME/bin:$PATH"   # neste computador, para achar o keytool

keytool -genkeypair -v \
  -keystore android/app/jampipe-release.jks \
  -alias jampipe \
  -keyalg RSA -keysize 2048 -validity 10000
```

O `keytool` pede uma senha para o keystore e a mesma senha para a chave. Se o
comando `keytool` não for encontrado, use o caminho completo do JDK, por exemplo
`"$HOME/.local/opt/jdk-21/bin/keytool"`. Escolha e guarde as senhas. O arquivo `.jks` fica em `android/app/` e já está no
`.gitignore`. **Nunca faça commit dele nem de `android/key.properties`.** Guarde
uma cópia de segurança: sem ela não é possível atualizar instalações existentes.

### 3.2 Configurar o build local

Crie `android/key.properties` com:

```properties
storeFile=jampipe-release.jks
storePassword=SUA_SENHA_DO_KEYSTORE
keyAlias=jampipe
keyPassword=SUA_SENHA_DA_CHAVE
```

Pronto. O próximo `flutter build apk --release` já sai assinado com essa chave.

### 3.3 Levar a chave para o GitHub Actions

No seu computador, gere o base64 do keystore:

```bash
base64 -w 0 android/app/jampipe-release.jks > /tmp/jampipe-keystore.b64
```

No GitHub, abra o repositório e vá em:

**Settings → Secrets and variables → Actions → New repository secret**

Crie estes quatro secrets:

| Nome do secret | Valor |
| --- | --- |
| `ANDROID_KEYSTORE_BASE64` | Todo o conteúdo de `/tmp/jampipe-keystore.b64` (uma linha, sem quebras). |
| `ANDROID_KEYSTORE_PASSWORD` | A senha do keystore. |
| `ANDROID_KEY_ALIAS` | `jampipe` (ou o alias que você escolheu). |
| `ANDROID_KEY_PASSWORD` | A senha da chave. |

O workflow escreve o keystore e o `key.properties` somente dentro do runner
temporário. Se os secrets não existirem, ele continua o build com a chave de debug
e mostra um aviso. Nesse caso, para atualizar o app depois talvez seja preciso
desinstalar a versão antiga.

## 4. Colocar o projeto no GitHub

1. Crie um repositório vazio em <https://github.com/new>. Escolha o nome que quiser
   (por exemplo `JamPipe`). Não marque "Add a README", `.gitignore` ou licença.
2. Na pasta do projeto:

```bash
git init -b main
git config user.name "Seu Nome"      # só na primeira vez, se ainda não tiver
git config user.email "seu@email"   # só na primeira vez, se ainda não tiver
git add .
git commit -m "feat: cria JamPipe com Flutter e NewPipe Extractor"
git branch -M main
git remote add origin https://github.com/SEU_USUARIO/JamPipe.git
git push -u origin main
```

Confira antes do commit que nenhum arquivo sensível será enviado:

```bash
git status
# não devem aparecer: android/key.properties, *.jks, android/local.properties, build/
```

Se o `git push` pedir senha, use um Personal Access Token do GitHub ou o GitHub CLI
(`gh auth login`) como senha; o GitHub não aceita mais senha comum no terminal.

## 5. Versões e releases no GitHub

### 5.1 Regra de versão

No `pubspec.yaml`:

```yaml
version: 1.0.0+1
#       ^^^^^ ^
#       |     └─ versionCode (número interno; sempre aumente em cada release)
#       └─────── versionName (aparece no Android)
```

- A tag do Git deve ser **exatamente** `v` + `versionName`: `1.0.0+1` → tag `v1.0.0`.
- O workflow confere isso e falha com mensagem clara se a tag não combinar.
- Exemplos de evolução:

| Mudança | `version` no pubspec | Tag |
| --- | --- | --- |
| Primeira versão | `1.0.0+1` | `v1.0.0` |
| Correção de bug | `1.0.1+2` | `v1.0.1` |
| Novo recurso | `1.1.0+3` | `v1.1.0` |
| Mudança grande | `2.0.0+4` | `v2.0.0` |

O número depois do `+` nunca pode diminuir nem repetir.

### 5.2 Testar o workflow sem publicar uma tag

1. Envie o código para a branch `main`.
2. Abra **Actions → JamPipe Release (APK + IPA) → Run workflow → Run workflow**.
3. Ao terminar, o workflow cria (ou atualiza) a Release `JamPipe v1.0.0` com os
   APKs e o `JamPipe-1.0.0-unsigned.ipa`. Baixe o `.ipa` direto em **Releases**.
   Os artifacts `JamPipe-1.0.0-android` e `JamPipe-1.0.0-ios` também ficam na
   página do run; o artifact `-ios` é um `.zip` que contém o `.ipa`.
4. Esse caminho manual também cria a tag `v1.0.0` no GitHub (a mesma que uma
   tag enviada por `git push`).

### 5.3 Publicar uma versão (tag)

```bash
# 1) Edite pubspec.yaml: version: 1.0.0+1
# 2) Faça commit da versão
git add pubspec.yaml
git commit -m "chore: prepara versão 1.0.0"

# 3) Crie a tag e envie tudo
git tag -a v1.0.0 -m "JamPipe 1.0.0"
git push origin main
git push origin v1.0.0
```

Ao receber a tag `v1.0.0`, o workflow (`.github/workflows/release.yml`) roda três
jobs:

1. **Validar versão:** confere se a tag combina com o `pubspec.yaml`.
2. **APK (Android), em `ubuntu-latest`:** instala Flutter 3.50.4, Java 21 e as
   dependências; roda `flutter analyze` e `flutter test`; gera
   `JamPipe-1.0.0-universal.apk`, `JamPipe-1.0.0-arm64-v8a.apk`,
   `JamPipe-1.0.0-armeabi-v7a.apk` e `JamPipe-1.0.0-x86_64.apk`;
   gera `SHA256SUMS.txt`; guarda o artifact `JamPipe-1.0.0-android`; e cria a
   **Release** `JamPipe v1.0.0` com os APKs e as notas automáticas.
3. **IPA sem assinatura (iOS), em `macos-latest`:** instala Flutter 3.50.4, roda
   `flutter build ios --release --no-codesign` e empacota
   `JamPipe-1.0.0-unsigned.ipa` (`Payload/Runner.app` compactado em zip). Gera
   `SHA256SUMS-ios.txt`, guarda o artifact `JamPipe-1.0.0-ios` e anexa o IPA +
   checksum à mesma Release.

Acompanhe em **Actions** e baixe em **Releases**. Se preferir, crie a release
manualmente em **Releases → Draft a new release**, escolha a tag já enviada e anexe
os APKs baixados do artifact.

Para o workflow poder criar a release, ele já declara `permissions: contents: write`.
Não é preciso mudar a permissão global do repositório.

### 5.4 Se errou a tag ou o número da versão

```bash
git tag -d v1.0.0
git push origin :refs/tags/v1.0.0
# corrija pubspec.yaml, faça commit e crie a tag de novo
```

## 6. Instalar no Android

1. Baixe o APK da página **Releases** do repositório.
   - Celular moderno: `JamPipe-1.0.0-universal.apk` (funciona em qualquer aparelho)
     ou `JamPipe-1.0.0-arm64-v8a.apk` (menor, só ARM 64 bits).
   - Celular antigo de 32 bits: `JamPipe-1.0.0-armeabi-v7a.apk`.
   - Emulador: `JamPipe-1.0.0-x86_64.apk`.
2. Abra o arquivo no celular. O Android vai pedir permissão para instalar apps
   desconhecidos pelo navegador/gerenciador de arquivos. Ative e confirme.
3. Abra o **JamPipe**. A primeira tela carrega a aba "Ao vivo"; use as abas
   (News, IT, Música, Geopolítica, Arte...) ou a busca.

Por USB:

```bash
adb install -r build/app/outputs/flutter-apk/app-release.apk
# ou, para um APK baixado:
adb install -r JamPipe-1.0.0-universal.apk
```

Se aparecer `INSTALL_FAILED_UPDATE_INCOMPATIBLE`, o APK novo foi assinado com uma
chave diferente do instalado (por exemplo, um build de debug antigo). Desinstale o
JamPipe antigo e instale de novo; com a chave fixa configurada isso não acontece
mais entre releases.

### 6.1 Instalar o IPA no iPhone (arquivo sem assinatura)

O arquivo `JamPipe-1.0.0-unsigned.ipa` da Release é o app compilado para iPhone,
**sem assinatura e sem criptografia FairPlay**. Ele não abre no iPhone de fábrica:
o iOS exige uma assinatura válida para executar qualquer app.

Para rodar num iPhone comum, baixe o IPA no PC e reassine/o instale com uma
ferramenta de sideload, por exemplo:

- **Sideloadly** (Windows/macOS) ou **AltStore** — instalam o IPA reassinado com o
  seu Apple ID. O app expira em 7 dias no Apple ID comum e precisa ser renovado.
- **TrollStore** — para versões de iOS compatíveis e sem jailbreak que o suportem;
  instala o IPA direto no aparelho.
- **Jailbreak** com Filza/Installer — instala o IPA sem assinar.

Passos gerais no Sideloadly/AltStore: conecte o iPhone ao PC, abra a ferramenta,
arraste o `.ipa`, informe seu Apple ID, clique em iniciar e, no iPhone, confie no
perfil em **Ajustes → Geral → VPN e Gerenciamento de Dispositivo**. Depois abra o
**JamPipe**.

Se quiser um IPA já assinado para distribuição (TestFlight/Ad Hoc), o job iOS do
workflow precisa de certificado e provisioning profile da Apple (secrets
adicionais), que não estão incluídos aqui.

## 7. Atualizar o app depois

1. Edite o código.
2. Aumente a versão no `pubspec.yaml` (veja a tabela da seção 5.1).
3. Rode localmente `flutter analyze`, `flutter test` e, se quiser, `flutter build apk --release`.
4. Faça commit, crie a tag e envie:
   ```bash
   git add .
   git commit -m "feat: descreve a mudança"
   git tag -a v1.1.0 -m "JamPipe 1.1.0"
   git push origin main
   git push origin v1.1.0
   ```
5. Baixe o APK da nova Release e instale por cima (ou `adb install -r ...`).

## 8. Atualizar o NewPipe Extractor

O YouTube muda com frequência; o NewPipe Extractor é atualizado para acompanhar.
A versão está fixada em `android/app/build.gradle.kts`:

```kotlin
implementation("com.github.teamnewpipe:NewPipeExtractor:v0.27.2")
```

Veja as novidades em <https://github.com/TeamNewPipe/NewPipeExtractor/releases>.
Para atualizar, troque `v0.27.2` pela versão nova, rode os testes e gere um APK de
teste. Se a API do Extractor mudar, ajuste `Gateway.kt`. Depois publique uma nova
versão do JamPipe.

## 9. Problemas comuns

| Sintoma | O que fazer |
| --- | --- |
| "O YouTube pediu uma verificação" / "confirme que não é um robô" | O YouTube limitou temporariamente a rede. Espere alguns minutos ou troque de Wi-Fi/rede móvel. |
| Busca vazia ou erro de rede | Teste a internet no aparelho e toque em "Tentar novamente". |
| Vídeo não toca em uma qualidade | Escolha outra qualidade na seção "Qualidade"; o app também tenta a próxima automaticamente. |
| `flutter doctor` reclama do Android | Aceite as licenças com `flutter doctor --android-licenses` e confira `ANDROID_HOME`. |
| Workflow falha em "Validar versão" | A tag precisa ser `v` + a versão antes do `+` no `pubspec.yaml`. Corrija e envie a tag de novo. |
| Workflow não criou Release | Ele cria/atualiza a Release no push de tag `vX.Y.Z` e também no `workflow_dispatch`. Confira em **Releases**; se falhar, veja o log do passo "Publicar GitHub Release". |
| Onde está o IPA | Em **Releases**, arquivo `JamPipe-1.0.0-unsigned.ipa`. O artifact `JamPipe-x.y.z-ios` do Actions é um `.zip` com esse `.ipa` dentro. |
| APK não instala por cima do antigo | Assinaturas diferentes. Use sempre a chave fixa ou desinstale uma vez. |
| IPA não instala no iPhone | É normal: o IPA é sem assinatura. Reassine com Sideloadly/AltStore ou use TrollStore/jailbreak (seção 6.1). |
| Job iOS falhou no build | Veja o log do job "IPA sem assinatura (iOS)" no GitHub Actions; ele roda em macOS com Xcode do runner. Baixe o artifact `JamPipe-x.y.z-ios` quando passar. |
| `key.properties` foi commitado por engano | Remova do Git, troque as senhas e gere outro keystore; nunca deixe segredos no repositório. |

## 10. Estado verificado nesta máquina (27/12/2026)

- `flutter analyze`: sem problemas.
- `flutter test`: 7 testes passaram (formatação de duração, visualizações e modelos).
- Configurações: `SettingsChannel.kt` e a chamada de busca com idioma/região foram
  compilados com `./gradlew compileDebugKotlin`. A busca real do extrator Dart com
  `hl`/`gl` (por exemplo, `news 2025` em `en/US`) devolveu 20 vídeos e próxima
  página. A tela de configurações, o botão e o salvamento no aparelho **não foram
  vistos em aparelho físico**; o `AppDelegate.swift` do iOS não foi compilado
  nesta máquina (sem Xcode).
- `flutter build apk --debug` e `flutter build apk --release`: concluídos. O APK universal
  foi conferido com `aapt2` e `apksigner`: pacote `com.jampipe.app`, nome JamPipe,
  minSdk 24, targetSdk 36, ABIs arm64-v8a/armeabi-v7a/x86_64. Como não havia
  `android/key.properties`, ele saiu assinado com a chave de debug.
- NewPipe Extractor v0.27.2 testado contra o YouTube real: a busca retornou 20 vídeos;
  a busca paginada devolveu mais 20 na página seguinte; a extração de
  título, canal, descrição, relacionados e formatos funcionou. "Música" e
  "Filmes e séries" retornaram vazias e foram omitidas da tela inicial.
- O HLS extraído foi aberto com `ffprobe` e `ffmpeg`: contém vídeo H.264 e áudio AAC,
  e 2 segundos foram decodificados sem erro.
- **Não testado em aparelho Android físico**: nenhum aparelho estava conectado via
  ADB. A instalação e o player no seu Android precisam ser conferidos por você.
- A assinatura fixa foi testada com um keystore temporário (caminho relativo e
  absoluto) e o APK saiu com o certificado de teste; a chave e o `key.properties`
  temporários foram removidos. Os APKs em `dist/` continuam assinados com debug.
- Extrator do iOS (`lib/services/youtube_web.dart`) testado contra o YouTube real
  nesta máquina Linux: a busca retornou 20 vídeos; a busca paginada devolveu
  mais 20 na página seguinte (token de continuação); as buscas por notícias,
  tecnologia, música, geopolítica, arte, podcast e ao vivo devolveram 20 itens
  cada; a extração devolveu título, canal,
  descrição, 20 relacionados e 1 formato MP4 progressivo 360p com URL direta.
- O projeto iOS foi gerado (`flutter create --platforms=ios`), com bundle
  `com.jampipe.app`, nome JamPipe e ícones próprios nos tamanhos do AppIcon.
  Ele **não foi compilado nesta máquina** (Linux não tem Xcode); o IPA só é
  montado pelo job `ios` do workflow em `macos-latest`.
- O workflow `.github/workflows/release.yml` passou no `actionlint` e o passo de
  versão foi simulado localmente (tag certa passa, tag errada falha). Ele só será
  executado de verdade depois que você enviar o repositório e criar uma tag (ou
  rodar manualmente em Actions).
- **27/12/2026 — extração do vídeo com vários clientes:** o extrator Dart foi
  testado contra o YouTube real com os clientes ANDROID_VR (1.60.19), ANDROID
  (21.26.364), IOS (21.26.4) e VISIONOS (1.02). Todos devolveram `OK`; ANDROID_VR
  e ANDROID deram MP4 360p (itag 18) e a URL do MP4 respondeu `206` (o vídeo
  toca); IOS e VISIONOS deram HLS e o manifesto + variante + segmento
  responderam `200`. A conexão forçada só por IPv4 (usada quando o IPv6 leva o
  bloqueio "confirme que você não é um robô") foi testada com `HttpClient` em
  Dart e devolveu `200` no player. A ordenação de clientes, o IPv4 e o teste em
  iPhone/Android físico ainda precisam ser conferidos por você depois do próximo
  build.

## 11. Licença e créditos

- Código do JamPipe: **GNU GPL v3** (veja `LICENSE`), por usar o NewPipe Extractor.
- [NewPipe Extractor](https://github.com/TeamNewPipe/NewPipeExtractor), mantido pela
  equipe NewPipe e pela NewPipe e.V., é software livre sob GPLv3.
- JamPipe não é afiliado ao NewPipe, ao YouTube ou ao Google. "YouTube" é marca do
  Google. O app não faz login, não contorna anúncios dentro do vídeo e não baixa
  conteúdo; ele apenas reproduz os formatos públicos que o Extractor encontra.
- No iOS, o extrator em Dart segue a mesma API interna usada pelo NewPipe
  Extractor, mas não contém código do Extractor (que é Java/Kotlin).
- Use somente para conteúdo permitido na sua jurisdição e respeite os direitos autorais.
# JamPipe
