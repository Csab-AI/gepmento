# Külső összetevők / Third-party components

A tároló csak saját forráskódot tartalmaz. Az alábbi összetevőket a fordítás (`tools/fetch_deps.sh`) vagy a felhasználó tölti le a hivatalos forrásukból, rögzített ellenőrzőösszeggel.

| Összetevő | Verzió | Licenc | Forrás | Hogyan kerül a pendrive-ra |
|---|---|---|---|---|
| wllama (`@wllama/wllama`, `@wllama/wllama-compat`) – a llama.cpp WebAssembly-változata | 4.0.0 | MIT | https://github.com/ngxson/wllama | fordításkor, npm-ről (`engine.js`, `core.wasm`, `compat.wasm`) |
| llama.cpp (a wllama része) | – | MIT, © The ggml authors | https://github.com/ggml-org/llama.cpp | a wllama fájljaiban |
| Ubuntu 24.04 magyar nyelvi csomagok (language-pack-hu, language-pack-gnome-hu, hunspell-hu, hyphen-hu, libreoffice-l10n-hu) | lásd `tools/fetch_deps.sh` | GPL / LGPL / MPL (csomagonként a `/usr/share/doc/*/copyright` szerint) | http://archive.ubuntu.com/ubuntu | fordításkor |
| Multimédia-kodekek (`mint-meta-codecs` és függőségei: gstreamer1.0-plugins-bad/ugly/libav, libavcodec-extra60, libdvdcss2 stb.) | lásd `tools/offline_csomagok.lista` | GPL / LGPL / MPL (csomagonként a `/usr/share/doc/*/copyright` szerint) | http://archive.ubuntu.com/ubuntu, http://packages.linuxmint.com | fordításkor, a pendrive `Nyelv/mint22/kodek/` mappájába (ellenőrzőösszeggel) |
| Firefox és Thunderbird (Linux Mint csomagok) a magyar nyelvi csomagjukkal | lásd `tools/offline_csomagok.lista` | MPL-2.0 és más szabad licencek | http://packages.linuxmint.com | fordításkor, a pendrive `Nyelv/mint22/bongeszo/` mappájába |
| Broadcom Wi-Fi meghajtó (`broadcom-sta-dkms`, `bcmwl-kernel-source`) | a Mint ISO-ban lévő | Broadcom szabad felhasználású, de zárt licenc (restricted) | a Linux Mint ISO `pool` mappája | nem része a kiadásnak: a telepítő a Mint ISO-ból teszi fel, ha Broadcom Wi-Fi-kártyát talál |
| nvme-cli | 2.8-1ubuntu0.1 | GPL-2.0 | http://archive.ubuntu.com/ubuntu | fordításkor |
| Ventoy 1.1.19 (Windows-kiadás) | a Microsoft Store-csomag és a pendrive-író a pendrive-ra telepíti | GPL-3.0 | https://www.ventoy.net/ | a Store-csomag változatlanul tartalmazza a hivatalos `ventoy-1.1.19-windows.zip`-et (SHA-256 `08c5b2ff…5b00`); a megfelelő forráskód: https://github.com/ventoy/Ventoy/releases/tag/v1.1.19 |
| Linux Mint 22.3 | a felhasználó tölti le | GPL és egyéb szabad licencek | https://linuxmint.com/ | nem része a kiadásnak |
| antiX 26.1 | a felhasználó tölti le | GPL és egyéb szabad licencek | https://antixlinux.com/ | nem része a kiadásnak |
| Qwen3-0.6B / Qwen3-1.7B (GGUF) | a felhasználó tölti le | Apache-2.0, © Qwen Team | https://huggingface.co/Qwen/Qwen3-0.6B-GGUF, https://huggingface.co/unsloth/Qwen3-1.7B-GGUF | nem része a kiadásnak |

The MIT license text for wllama and llama.cpp is included in their upstream packages; the Apache-2.0 text is at https://www.apache.org/licenses/LICENSE-2.0.
