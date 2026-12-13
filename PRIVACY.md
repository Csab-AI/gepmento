# Adatvédelem / Privacy

**A Gépmentő semmilyen adatot nem küld sehová.**

- A `FELMERES.exe` csak helyben olvassa a gép adatait (processzor, memória, indítási mód), és csak a képernyőn mutatja meg. Nem ír fájlt, nem használ hálózatot.
- A telepítő a felmérést és a telepítés naplóját csak a gépen tárolja (`/tmp/masodik-rajt-telepites.log`, a telepített rendszerben `/var/log/installer/`). Hálózatot nem használ.
- A Segéd a célgépen csak a `127.0.0.1` címen, véletlen elérési úttal fut; a kérdések és a válaszok a gépen maradnak, a böngésző bezárásakor elvesznek. A helyi AI-modell a gépen fut.
- A fordítószkript (`tools/fetch_deps.sh`) csak a fordítás közben tölt le, kizárólag a `THIRD_PARTY.md`-ben felsorolt hivatalos forrásokból.

The tool does not collect, store remotely or transmit any data. All assessment, logging and assistant conversations stay on the local machine.
