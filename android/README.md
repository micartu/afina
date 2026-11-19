# Afina — Android client

A Kotlin + Jetpack Compose port of the iOS app in `../ios`. It has the same
features, the same data and the same offline-first behaviour.

## Architecture

MVI, one store per screen:

| Layer | Where | Counterpart on iOS |
| --- | --- | --- |
| State / Action / Effect | `ui/<scene>/*State.kt` | `*Store.State`, `*Store.Action` |
| Store | `ui/<scene>/*Store.kt` | `*Store` |
| View | `ui/<scene>/*Screen.kt` | SwiftUI `View` |
| Glue | `ui/<scene>/*ViewModel.kt` | `ObservableObject` in the scene |

* `core/mvi` — `MviState`, `MviAction`, `MviEffect`, `MviStore` (a `StateFlow`
  of state plus a `SharedFlow` of effects) and `MviViewModel`.
* A store never navigates itself: it emits an effect (`OpenEditor`,
  `ShowAlert`, `Dismiss`, `LoggedIn`, …) which the screen or the shell handles.
* `data/repository/FinanceCache` is the single source of truth (Room). The
  screens only read from the cache; `SyncService` moves data to/from the API
  service and never blocks the UI.

```
ui/root        session gate (login ↔ shell)
ui/tabbar      bottom bar + routes + editor sheets
ui/start       money flow diagram, search, recent operations
ui/transaction transaction editor (create / edit / delete)
ui/accounts    account list
ui/account     account detail
ui/account     account editor (accountEditor.*)
ui/statistics  local counters + sync
ui/login       Keycloak login
```

## Build

Toolchain: **Gradle 9.9.1 + AGP 9.4.1 + Kotlin 2.3.20**, built-in Kotlin (no
`kotlin-android` plugin), `compileSdk`/`targetSdk` 37, Java bytecode target 17.
This stack runs on the JDK 25 that Android Studio 2026.x bundles (Gradle 9.8 is
the first release that supports JVM 25), so no extra JDK has to be installed.

```bash
./gradlew :app:assembleDebug        # APK → app/build/outputs/apk/debug/
./gradlew :app:testDebugUnitTest    # JVM tests (Robolectric for Room)
```

The backend URLs live in `gradle.properties` (`afina.*`); the defaults are
`http://localhost:5455` (API) and `http://localhost:8080` (Keycloak), which the
emulator reaches through a tunnel set up by `scripts/emulator-tunnel.sh`.

### Talking to the local Aspire backend

Start the backend, then tunnel both ports into the emulator:

```bash
../scripts/emulator-tunnel.sh          # adb reverse tcp:5455 / tcp:8080
./gradlew :app:installDebug
```

`adb reverse` is needed because Aspire's DCP proxy only binds the host loopback
(`127.0.0.1:5455`, `[::1]:5455`). The emulator's `10.0.2.2` alias points at the
host's LAN-facing interface, where nothing listens on those ports — only
Keycloak, published by Docker on `0.0.0.0:8080`, is reachable via `10.0.2.2`.
Repeat the script after every emulator restart. Verify from the device with:

```bash
adb shell 'printf "GET /health HTTP/1.0\r\n\r\n" | nc -q 3 localhost 5455'
```

### Importing in Android Studio

The project needs *no* Gradle-JDK setting: Settings → Build, Execution,
Deployment → Build Tools → Gradle → **Gradle JDK = Embedded JDK (JetBrains
Runtime 25)** is enough. Only if you want the build on a different JDK, either
pick it in that dialog or pin it in `gradle.properties`:

```properties
org.gradle.java.home=/Library/Java/JavaVirtualMachines/temurin-21.jdk/Contents/Home
```

Any JDK from 17 up works; the app bytecode stays on Java 17 regardless.

## Signing in

Login is Keycloak's resource-owner-password grant against the `webfrontend` client
(the same client and secret as `AfinApp.frontend/.env.local` and the iOS target).
The token request is form encoded exactly like `scripts/kc-login.sh`:

```
POST /realms/afinapp/protocol/openid-connect/token
Content-Type: application/x-www-form-urlencoded

grant_type=password&client_id=webfrontend&client_secret=...&username=...&password=...&scope=openid email profile
```

The credentials go in the **body only** — do not add an HTTP Basic header as well,
Keycloak rejects a client that authenticates twice.

To obtain a realm password for testing:

```bash
../scripts/kc-login.sh michael afina123   # verifies the grant works
```

## Debug launch parameters

The same switches as the iOS launch arguments. They are stored in the debug
`SharedPreferences` file (`afina.debug`) and read at process start:

| Flag | Effect |
| --- | --- |
| `afina-demo-data` | seed the local cache with demo data |
| `afina-selftest` | print the cache contents and the sync result |
| `afina-syncprobe` | log in with `AFINA_PROBE_LOGIN` / `AFINA_PROBE_PASSWORD` and sync |

```bash
# turn a flag on (needs root or a debuggable build + `adb shell run-as`)
adb shell run-as com.bearmoni.Afina.debug \
  sh -c 'mkdir -p shared_prefs && cat > shared_prefs/afina.debug.xml <<XML
<?xml version="1.0" encoding="utf-8" standalone="yes" ?>
<map><boolean name="afina-demo-data" value="true" /></map>
XML'
adb shell am force-stop com.bearmoni.Afina.debug && adb shell am start -n com.bearmoni.Afina.debug/com.bearmoni.afina.MainActivity
```
