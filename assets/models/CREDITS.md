# Crédits des modèles 3D

Tous les modèles du dossier `assets/models/quaternius/` sont de **Quaternius** (https://quaternius.com, https://www.patreon.com/quaternius), placés par l'auteur sous licence **CC0 1.0 Universal** (domaine public, https://creativecommons.org/publicdomain/zero/1.0/). Le texte de licence fourni avec les packs est copié dans `quaternius/License-Quaternius-CC0.txt`. La CC0 n'impose pas de mention ; on la fait quand même.

| Dossier | Pack d'origine (Quaternius) | Fichiers |
|---|---|---|
| `characters/` | Animated Women Characters (fév. 2019), Animated Men Characters (fév. 2019) | Female_Casual, Female_Alternative, Male_Casual, Male_LongSleeve |
| `rocks/` | Rocks, Flowers & Grass Pack (juil. 2016) | Rock1 à Rock8 |
| `bushes/` | Bush Pack (juin 2016) | Bush1, Bush2, MediumBush, SmallBush, SmallBush2, SmallBush3 |

## Provenance et conversion

- Les sites quaternius.com et kenney.nl n'étaient pas joignables depuis l'environnement de développement. Les fichiers sources (.fbx, .blend) ont été pris dans le dépôt public https://github.com/beep2bleep/FreeAssetsByKenneyNLandQuaternius (commit `dea756b`, 2019), qui redistribue les packs gratuits de Quaternius avec leur fichier `License.txt` d'origine.
- Conversion en `.glb` avec Blender (module Python `bpy` 5.2) : import, application des transformations, export glTF binaire avec animations. Les matériaux d'origine sont remplacés dans le jeu par l'ombrage maison (`scripts/style.gd`).
- Les quatre personnages (`characters/*.glb`) ont été modifiés à la conversion pour ne plus paraître facettés : normales d'origine ignorées (`use_custom_normals=False`), faces lissées, une subdivision de surface (niveau 1) appliquée avant l'armature. La licence CC0 autorise ces modifications.

## Personnage modelé d'essai (`mpfb/perso_mpfb.glb`)

- Corps, visage, mains et squelette générés avec **MPFB 2.0.18** (MakeHuman Plugin for Blender, https://github.com/makehumancommunity/mpfb2, commit `d9648f3`), à partir de son maillage de base, de ses cibles de morphologie et de son squelette « game_engine ». Ces éléments de base sont placés sous **CC0** par la communauté MakeHuman (fichier `LICENSE.ASSETS.md` du dépôt, et https://static.makehumancommunity.org/about/license.html).
- Le code de MPFB est sous GPL-3.0-or-later : il sert d'outil de fabrication et n'est ni copié dans ce dépôt ni livré avec le jeu.
- Vêtements, cheveux et sourcils fabriqués par `tools/perso/build_mpfb.py` à partir des volumes d'aide du maillage de base ; aucun élément des packs téléchargeables de MakeHuman n'est utilisé.
- Statut : essai dans le laboratoire de style (`--lab 3 --lab-perso 1`). Le jeu ne l'utilise pas.

## Personnage modelé habillé avec les packs MakeHuman (`mpfb/perso_mpfb_packs.glb`)

Même corps que ci-dessus, avec des habits et des cheveux tirés des packs d'éléments de la communauté MakeHuman (https://static.makehumancommunity.org/assets/assetpacks.html). Seuls des éléments indiqués **CC0** sur la page de leur pack sont utilisés ; les couleurs de leurs textures ne sont pas reprises (aplats maison). Depuis le 29/11/2026, le relief de ces textures (galons, coutures, mailles du gilet et son emblème d'oiseau, lanières des bottes) est repris en niveaux de gris dans `mpfb/detail_tunique.png`, `detail_pantalon.png` et `detail_bottes.png`, fabriqués par `tools/perso/detail_maps.py` à partir des textures d'origine des trois habits de RehmanPolanski (CC0, qui autorise ces œuvres dérivées). Les yeux, les cils, la sacoche et les broderies de la cape sont faits maison (`tools/perso/build_mpfb.py`, `lab/perso_modele.gd`, `lab/cape.gdshader`).

| Élément | Auteur | Pack | Licence indiquée |
|---|---|---|---|
| `rehmanpolanski_viking_tunic` (tunique et ceinture) | RehmanPolanski | suits02 (https://static.makehumancommunity.org/assets/assetpacks/suits02.html) | CC0 |
| `rehmanpolanski_viking_pants` (pantalon) | RehmanPolanski | suits02 | CC0 |
| `rehmanpolanski_viking_boots` (bottes) | RehmanPolanski | suits02 | CC0 |
| `culturalibre_hair_05` (cheveux) | culturalibre | hair01 (https://static.makehumancommunity.org/assets/assetpacks/hair01.html) | CC0 |

- Modifications faites par `tools/perso/build_mpfb.py` (avec `MH_PACKS`) : ajustement au corps par MPFB, jupe de la tunique légèrement évasée et rattachée aux cuisses, pantalon resserré sous la tunique.
- Statut : essai dans le laboratoire de style (`--lab 3 --lab-perso 2`). Le jeu ne l'utilise pas.

## Personnage du futur végétal et lumineux (`mpfb/futur_vegetal.glb`)

Même corps MPFB que ci-dessus, décrit par la fiche `mpfb/futur_vegetal.json` (lue par `tools/perso/build_mpfb.py` et par `lab/perso_modele.gd`).

| Élément | Auteur | Pack | Licence indiquée |
|---|---|---|---|
| `thegreatengineer_galactic_warrior_uniform` (uniforme à panneaux, col, ceinture, bottes) | thegreatengineer (nom du dossier ; le fichier `.mhclo` indique « author: unknown ») | suits02 (https://static.makehumancommunity.org/assets/assetpacks/suits02.html) | CC0 (page du pack et ligne « license: CC0 » du fichier `.mhclo`) |
| `culturalibre_hair_05` (cheveux) | culturalibre | hair01 | CC0 |

- Les couleurs de la texture d'origine de l'uniforme ne sont pas reprises. `mpfb/futur_vegetal_uniforme.png` en est dérivée par `tools/perso/detail_maps.py` : relief du tissu en niveaux de gris (rouge), zones de panneaux (vert), de lignes (bleu) et de lumières (vert et bleu), recolorées par `lab/perso_detail.gdshader` avec la palette de la fiche.
- Le manteau de pétales, la collerette et le bourgeon lumineux sont faits maison (`lab/perso_modele.gd`, `lab/cape.gdshader`).
- La cosse du dos, ses sangles et sa pousse sont faites maison (`lab/perso_modele.gd`, `lab/cosse.gdshader`).
- Le pantalon reçoit une coupe droite et l'usure de l'uniforme (tissu élimé, teinte du pantalon et des bottes, lumières éteintes) est peinte par nos outils (`tools/perso/build_mpfb.py`, `tools/perso/usure.py`) : `mpfb/futur_vegetal_cosse_uniforme_usure.png` est donc une image maison.
- Non vérifié : si cet uniforme s'inspire d'une œuvre précise. Il est recoloré et complété ; à remplacer si une ressemblance est signalée.
- Statut : essai dans le laboratoire de style (`--lab 3 --lab-perso 1 --lab-fiche futur_vegetal`). Le jeu ne l'utilise pas.
