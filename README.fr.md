# Parasite Launcher

> [English version](README.md)

Un lanceur Mac pour **Parasite Eve** et **Parasite Eve II**. Il installe les portages natifs de
[khasinski](https://github.com/khasinski), les tient à jour et les lance avec vos propres images disque.

**[Télécharger Parasite Launcher](https://github.com/matguitarist/ParasiteLauncher/releases/latest/download/ParasiteLauncher.dmg)** · macOS 26 ou plus récent, Apple Silicon.

**Aucun fichier de jeu n’est inclus.** Il vous faut vos propres disques.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/screenshots/play-dark.webp">
  <img src="docs/screenshots/play-light.webp" alt="Page Jouer de Parasite Launcher pour Parasite Eve et Parasite Eve II">
</picture>

## Ce qu’il fait

- Reconnaît vos disques quand vous les déposez, et explique ce qui ne va pas quand l’un d’eux ne convient pas.
- Télécharge chaque portage depuis ses propres versions GitHub, et vérifie sa somme de contrôle et sa signature.
- Garde des profils : chacun a ses sauvegardes, ses réglages et ses mods.
- Sauvegarde vos parties avant chaque mise à jour, et quand vous le demandez, importe celles d’émulateurs comme DuckStation, et ouvre l’éditeur de sauvegardes de chaque portage sur les cartes d’un profil.
- Règle le détail de l’image, l’écran large, le lissage, le volume et plus avant de jouer.
- Affiche vos manettes et vous laisse choisir les boutons de manette du premier jeu, avec les noms de votre manette.
- Active les mods intégrés du premier jeu et ajoute des traductions de la communauté.

## Ce qu’il faut

- Un Mac avec puce Apple et macOS 26.
- **Parasite Eve** : les deux disques, nord-américains ou japonais, en CUE avec BIN, CHD ou ISO.
- **Parasite Eve II** : les deux disques nord-américains, en CUE avec BIN, ou CHD. Son portage ne lit pas le CHD, alors
  le lanceur garde une copie décompressée, jusqu’à environ 700 Mo par disque.

Les portages sont jeunes : le premier est en bêta, et le second est au début de son développement ; il ne se joue
peut-être pas encore jusqu’à la fin.

## Compiler

```sh
./build.sh --open
swift test --scratch-path ~/Library/Developer/ParasiteLauncher/test-build
```

## Remerciements

- [parasite-eve-pc](https://github.com/khasinski/parasite-eve-pc) et
  [parasite-eve-ii-pc](https://github.com/khasinski/parasite-eve-ii-pc), les portages natifs, par khasinski.
- [PsyZ](https://github.com/Xeeynamo/psyz) de Xeeynamo, sur lequel reposent les deux
  ([la version des portages](https://github.com/khasinski/parasite-eve-psyz)).
- Les décompilations : [Parasite Eve](https://github.com/khasinski/parasite-eve-decomp) par khasinski et
  [Parasite Eve II](https://github.com/GabeRealB/parasite-eve-2-decomp) par GabeRealB et ses contributeurs.
- [libchdr](https://github.com/rtissera/libchdr) par Romain Tisserand et ses contributeurs, qui lit les images CHD. Ses
  licences sont dans [Vendor](Vendor/Third-Party%20Licenses.txt).
- Les projets HD Remaster de faligame pour [Parasite Eve](https://github.com/faligame/Parasite-Eve-HD-Remaster) et
  [Parasite Eve II](https://github.com/faligame/Parasite-Eve-2-HD-Remaster), dont les crédits ont lancé celui-ci.

Le lanceur est sous [licence MIT](LICENSE). Les portages ont la leur. Non officiel : sans lien avec Square Enix ni avec
les auteurs des portages. *Parasite Eve* est une marque de Square Enix.
