# Kódaláírási szabályzat / Code signing policy

**Állapot:** a projekt jelentkezik a SignPath Foundation nyílt forrású programjába. Jóváhagyás után a Windows-os kiadási fájlok (`FELMERES.exe`, később a pendrive-készítő) aláírása:

> Free code signing provided by [SignPath.io](https://about.signpath.io/), certificate by [SignPath Foundation](https://signpath.org/).

Addig a kiadások aláíratlanok; az ellenőrzőösszegek minden kiadás `SHA256SUMS.txt` fájljában szerepelnek.

## Mit írunk alá

Csak a projekt saját, ebből a nyilvános tárolóból a GitHub Actions által fordított fájljait. Külső fájlokat nem írunk alá a projekt nevében.

## Szerepkörök / Team roles

| Szerep | Ki |
|---|---|
| Szerzők (committers) | Darabos Csaba ([@Csab-AI](https://github.com/Csab-AI)) |
| Átnézők (reviewers) | Darabos Csaba |
| Jóváhagyók (approvers) – minden aláírási kérést kézzel hagynak jóvá | Darabos Csaba |

Külső hozzájárulás csak átnézés után kerül be. A tároló és a SignPath-fiók eléréséhez kétlépcsős azonosítás kötelező.

## Adatvédelem

Lásd: [PRIVACY.md](PRIVACY.md).
