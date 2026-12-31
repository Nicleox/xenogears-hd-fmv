# Xenogears HD FMV

Les vidéos de Xenogears agrandies ×4 par IA sur ta propre carte graphique, à partir de tes propres disques, pour
**[Xenogears HD](https://github.com/Vermili0n/xenogears-hd)** de Vermili0n.

*In English: [README.md](README.md)*

> **Ce dépôt ne contient aucune partie du jeu** : seulement un script et un plan des scènes (des numéros et des lettres).
> Les vidéos sont fabriquées sur ton PC à partir de tes propres disques. Elles sont pour ton usage personnel : merci de ne pas les partager.

## Ce que tu obtiens

- Les 29 vidéos des deux disques (31 minutes) en 1280 × 896, quatre fois l'original en 320 × 224. Xenogears HD les
  affiche à la place des originales, calées sur ses propres images de film et avec le son du jeu.
- Chaque scène agrandie avec le modèle qui lui convient (Real-ESRGAN) :
  - **scènes dessinées (dessin animé)** : `realesr-animevideov3`, fait pour la vidéo, stable d'une image à l'autre ;
  - **scènes en 3D, logos et générique de fin** : `realesrgan-x4plus`, qui garde les textures et les lettres là où
    les modèles « anime » donnent à la 3D un aspect de peinture.
- Le modèle ne change qu'aux changements de plan, jamais au milieu d'un plan.

## Ce qu'il te faut

- Windows 10 ou 11, 64 bits, et Xenogears HD (vérifié avec la 1.8, la 1.9.1 et la 2.1 ; depuis la 1.9, les sous-titres des
  vidéos s'affichent aussi par-dessus les vidéos HD, vérifié avec la traduction française v1.1).
- Tes disques **Xenogears (USA)** en **BIN + CUE** dans le dossier `Games` de Xenogears HD. Les traductions de fans qui
  gardent les vidéos américaines marchent aussi : la traduction française v1.1 a été vérifiée, ses vidéos sont
  identiques image par image. Une image CHD doit d'abord être convertie en BIN/CUE (`chdman extractcd`).
- **Java 8 ou plus récent**, pour jPSXdec ([adoptium.net](https://adoptium.net)).
- Une carte graphique compatible **Vulkan** (NVIDIA, AMD ou Intel) avec un pilote à jour. Plus elle est rapide, plus c'est court.
- Environ **15 Go libres** pendant la conversion (les images), environ **830 Mo** pour les vidéos à la fin.

## Mode d'emploi

1. Télécharge ce dépôt (**Code → Download ZIP**) et décompresse-le, idéalement **dans le dossier de Xenogears HD**
   (à côté de `Play.cmd`) : le script trouve alors le jeu tout seul.
2. Double-clique sur **`Convert-Movies.cmd`**. Au premier lancement, il télécharge les trois outils (environ 150 Mo)
   depuis leurs pages officielles et vérifie leur SHA-256.
3. Patiente : environ **40 minutes** sur une RTX 4090 Laptop. Les scènes en 3D sont la partie lente.
4. Joue. Les vidéos sont dans `movies\usa.disc1` et `movies\usa.disc2` de Xenogears HD. Les mêmes fichiers apparaissent
   aussi (en liens physiques, sans place en plus) sous les autres noms que le jeu peut demander : `usa.disc1.patched` et
   `usa.disc2.patched` pour les disques patchés comme les traductions, et `usa.undub.disc1`, `usa.undub.disc2` et leurs
   jumeaux `.patched` pour l'undub (voix japonaises, Xenogears HD 1.9 et suivantes).

Tu as déjà fait tes vidéos avec une version précédente de ce script ? Relance-le : les vidéos déjà là sont gardées,
seuls les liens manquants sont ajoutés.

Options, après `Convert-Movies.cmd` ou `Convert-Movies.ps1` :

| Option | Effet |
|---|---|
| `-GameDir "<dossier>"` | Le dossier de Xenogears HD, si le script n'est pas dedans |
| `-Only 1:13,2:00` | Seulement ces vidéos (`<disque>:<vidéo>` ; 1:13 est l'intro, 1:16 le titre) |
| `-Gpu 1` | La carte graphique utilisée par Real-ESRGAN (par défaut : son propre choix, en général la carte dédiée) |
| `-Tile 100` | La taille des morceaux de Real-ESRGAN, si la carte graphique manque de mémoire (par défaut : son propre choix) |
| `-Quality 9` | Qualité Theora, de 0 à 10 (9 par défaut) |
| `-Force` | Refaire les vidéos déjà présentes |
| `-KeepWork` | Garder les images dans `work\` |

## Comment ça marche

1. **jPSXdec** décode chaque vidéo du disque en images PNG (sans le son : le jeu joue le sien).
2. Les images de chaque scène vont au modèle que le plan lui attribue, et **Real-ESRGAN** les agrandit ×4 sur la carte graphique.
3. **FFmpeg** encode la vidéo en Ogg Theora à 15 images par seconde, le format que lit le moteur Godot de Xenogears HD.
   L'image 1 est le début du film : le calage du jeu (temps vidéo = (image − 1) / 15) ne demande aucun fichier en plus.
   L'encodage tourne sur le processeur pendant que la carte graphique passe à la vidéo suivante.

Mesuré sur une RTX 4090 Laptop :

| Étape | Vitesse |
|---|---|
| Scènes dessinées (`realesr-animevideov3`) | 45 à 70 images par seconde |
| Scènes en 3D (`realesrgan-x4plus`) | 6 à 9 images par seconde |
| Les deux disques, 27 972 images | environ 40 minutes |

## Des vidéos de quelques Ko ?

Sur certaines cartes graphiques, le modèle 3D (`realesrgan-x4plus`) rend des images toutes noires sans signaler d'erreur.
Le script contrôle maintenant chaque image : il réessaie par petits morceaux, puis fait ces scènes 3D avec le modèle des
dessins animés, qui garde moins de texture. Le journal (`work\log.txt`) donne le nom des cartes graphiques et les vidéos
concernées.

Les vidéos faites avec une version précédente ne sont pas recontrôlées : lance une fois `Convert-Movies.cmd -Force` pour
les remplacer. Si ton PC a deux cartes graphiques, essaie l'autre avec `-Gpu` et son numéro dans la
liste du journal.

## Le plan des scènes

`plan/scenes.json` donne, par disque et par vidéo : son nombre d'images, un contrôle (le MD5 des pixels d'une image
décodée, pour prévenir si un disque diffère) et ses plages `[première image, dernière image, modèle]` (`A` dessin animé, `G` 3D).
Il a été fait en découpant chaque vidéo à ses changements de plan (détection de scènes de FFmpeg, seuil 0,25) et en
regardant chaque plan. Les corrections sont bienvenues.

## Outils téléchargés au premier lancement

| Outil | Version | Source | Licence |
|---|---|---|---|
| jPSXdec | 2.1 | [github.com/m35/jpsxdec](https://github.com/m35/jpsxdec) | voir sa documentation |
| Real-ESRGAN ncnn Vulkan | 20220424 | [github.com/xinntao/Real-ESRGAN](https://github.com/xinntao/Real-ESRGAN) | BSD-3-Clause |
| FFmpeg | 9.1, build complet (shared) de gyan.dev | [github.com/GyanD/codexffmpeg](https://github.com/GyanD/codexffmpeg) | GPL v3 |

Ils vont dans `tools\` à côté du script, jamais dans Xenogears HD.

## Revenir en arrière

Supprime le dossier `movies` de Xenogears HD (ou seulement `usa.disc1`, `usa.disc2`, leurs jumeaux `.patched` et les
dossiers `usa.undub.*`).
Le jeu rejoue alors ses vidéos d'origine.

## Remerciements

- **Vermili0n** pour Xenogears HD, qui joue les vidéos de remplacement en phase avec le jeu.
- **thousandwheels-coder** pour l'essai des vidéos sur son portage Android et les noms des dossiers de l'undub.
- **m35** pour jPSXdec, **Xintao Wang et les auteurs de Real-ESRGAN**, **les développeurs de FFmpeg** et **Gyan Doshi** pour les builds.
- Xenogears et ses vidéos © Square Enix. Projet de fan, sans lien avec Square Enix ni approuvé par Square Enix.

Les scripts et le plan des scènes sont sous licence MIT.
