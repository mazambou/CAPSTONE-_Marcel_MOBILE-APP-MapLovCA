# Audit et implémentation Google Play Billing — MapLov

## Complément 14 — Présentation Premium (locale)

Les achats ponctuels précèdent les abonnements sur Android et dans le catalogue
web/iOS existant. Leur sélection et leurs parcours indépendants sont conservés.
Aucun produit Mode invisible ou Album secret n'a été ajouté : ces achats ne sont
pas présents dans les catalogues existants.

Les cartes Plus/VIP/Platinum affichent les avantages déjà configurés et les prix
mensuel/annuel disponibles. Sur Android, les prix viennent de Google Play ; une
économie exige des prix de même devise et de même mode, avec une différence
positive. Les durées et le toggle automatique/prépayé sont affichés uniquement
après ouverture de la carte. Le jeton et le produit natifs sélectionnés sont
transmis au parcours existant, avec sa confirmation et ses contrôles serveur.
Le premier clic sur une durée la sélectionne ; le second poursuit la confirmation.

Le web/iOS regroupe uniquement Plus et VIP, seuls abonnements déjà disponibles
auprès de ses fournisseurs. Les durées existantes sont conservées, les promotions
Stripe restent appliquées ; le prépayé est indiqué indisponible. Aucun nouveau
produit, paiement ou droit n'est créé. La commande de navigation invisible reste
accessible. Les anciens comparatifs répétés sont remplacés par les cartes du
catalogue, sans changer les fonctions de facturation.

Validation : suite Flutter hors tests golden **288 tests réussis** ; après la
finition des pictogrammes et quotas, **24 contrôles ciblés et rendus** réussis.
Analyse statique des cinq fichiers concernés : aucun problème. Vérification
visuelle FR sur mobile et grand écran, sans modification des références.

Livraison : client Flutter uniquement. Aucune migration ni fonction Edge à
redéployer. Aucun déploiement, commit/push, APK ou AAB généré pour ce complément ;
l'APK précédent ne contient pas ces changements d'interface.

## Déploiement autorisé — 8 décembre 2026

À la demande explicite de déploiement, les migrations suivantes ont été appliquées
au projet `heqkgexzlhdnmrkuikle` :

- `202612080001_platinum_cycle_repair.sql`
- `202612080002_billing_admin_final.sql`
- `202612080003_discovery_verified_tiebreak.sql`

Le dry-run final confirme : `Remote database is up to date.` Aucun changement
Edge n'était en attente. Les comparaisons avant/après confirment la conservation
intégrale des lignes d'abonnements, soldes, achats indépendants et promotion VIP,
ainsi que des cinq tâches Cron. Le lot Platinum historique est suspendu pendant
le retour au VIP ; les 4 Boosts et 30 Super Likes inutilisés restent conservés et
indisponibles tant que les conditions Platinum ne sont pas réunies.

La maintenance de 12:30 UTC a répondu HTTP 200 et s'est terminée sans erreur
Google Play ou remboursement, sans nouvelle allocation Platinum. Les RPC
d'administration et de maintenance conservent leurs protections d'accès.
Les achats commerciaux restent désactivés ; le périmètre sandbox serveur est
inchangé. Aucun secret, seuil promotionnel ou automatisme tiers modifié.

### APK Android de recette livré

- Package : `ca.maplov.app` ; version : `1.0.5+5`.
- Fichier : `build/app/outputs/flutter-apk/maplov-1.0.5+5-billing-test-signed.apk`.
- Taille : 95172242 octets ; architectures ARM64, ARMv7 et x86_64.
- Signature APK v2 vérifiée et certificat comparé à la clé Android existante.
- SHA-256 APK : `e2e3f48c703ecd262d98b7e1cdaa5b0dde8acb9e9792b7d4c54441717c3977bf`.
- SHA-256 certificat : `90e376a4090e2cc17ee79a8ce67cc36d736d2f2b4acb783a767c5d172ef581fa`.
- Les 99 sources Dart compilées correspondent aux fichiers locaux actuels.
- Mode Billing Test activé pour `heqkgexzlhdnmrkuikle`, autorisations sandbox
  contrôlées côté serveur, achats commerciaux toujours désactivés.

La compilation a utilisé une copie temporaire hors iCloud. Le plugin de
`integration_test`, réservé aux tests, a été exclu des dépendances de cette
copie uniquement pour éviter son enregistrement incorrect dans la release.
Les sources et dépendances de travail du dépôt sont préservées. Aucun AAB
recompilé, aucun commit/push et aucune publication Google Play.

Les mentions « préparation locale » ci-dessous décrivent les phases historiques
précédant ce déploiement. Aucun commit/push ni publication Google Play effectué.
La publication du client web reste liée au commit et au pipeline Cloudflare du
propriétaire du dépôt.

Mise à jour : 8 décembre 2026. Achats commerciaux désactivés ; sandbox activé
uniquement dans le périmètre serveur autorisé décrit ci-dessous.

## Complément 13 — Discovery et vérification des profils

Préparation locale uniquement, sans déploiement. Nouvelle migration :
`202612080003_discovery_verified_tiebreak.sql`, à ajouter aux deux migrations
Billing préparées dans la mission finale.

Le moteur serveur conserve tous ses filtres, contrôles d'accès, priorités et
limites de page. Le statut `is_verified` départage uniquement les profils dont
les clés existantes sont identiques, après la création et avant l'UUID final.
Le curseur et tous les ORDER BY utilisent la même clé. Une recherche nouvelle
émet `verified` dans son curseur ; une chaîne de curseurs antérieure conserve
intégralement son ancien ordre jusqu'au prochain chargement, sans bascule en
cours de pagination.

À la poursuite de la création de profil, le statut enregistré est relu. Les profils
non vérifiés voient le popup informatif demandé en FR/EN. « Vérifier mon profil »
ouvre le parcours de vérification existant ; « Ignorer pour le moment » poursuit
vers les préférences. Aucun popup pour un statut déjà vérifié, aucune nouvelle
condition d'admission à Discovery et aucune modification des règles obligatoires.

Validation : 25 assertions Discovery, dont départage effectif, conservation des
priorités, candidats inchangés et parcours complet des curseurs anciens/nouveaux.
La suite SQL de régression complète passe : **283 assertions**. Douze tests Flutter
ciblés passent : six cas du popup FR/EN, quatre du parcours de création de profil,
un de Discovery en paysage et un de langue. Analyse statique sans problème.

Fichiers ciblés : migration 0003, `profile_setup_page.dart`, `locale_service.dart`,
`discover_pagination_test.sql`, `discovery_verification_prompt_test.dart` et adaptation
du test de poursuite de profil dans `widget_test.dart`. Aucun fichier de classement
Flutter, paiement, avantage Platinum ou fonction Edge modifié par ce complément.

## Mission finale après recette — 8 décembre 2026

**Corrections locales uniquement.** Aucun déploiement, migration distante, secret,
paiement, activation commerciale, commit/push, APK ou AAB pendant cette mission.
Les étapes de production plus bas appartiennent aux missions antérieures.

### Cause exacte de l'anomalie Platinum

Lecture seule des registres du compte de recette, heures de Toronto du 7 décembre :

| Preuve serveur | Résultat |
| --- | --- |
| Début Platinum | 22:18:21 |
| Création du lot | 22:20:06 : 4 Boosts / 30 Super Likes |
| Expiration enregistrée du lot | **22:23:20**, fin initiale du court abonnement sandbox |
| Période mensuelle du lot | Jusqu'au 7 janvier 2027 à 22:18:21 |
| Retrait des crédits du solde | 22:25:04 ; retour à 34 crédits indépendants |
| Fin réelle après renouvellements | 22:53:21 |
| Réactivation prépayée | 22:56:52 ; Cron 23:00 : vérifié, aucun nouveau lot |

Le worker utilisait `least(fin_du_cycle, expiration_initiale_de_la_source)` et ne
prolongeait jamais le lot lors des renouvellements. L'expiration remettait ses
compteurs à zéro sans conserver la distinction entre consommation et retrait.
L'unicité du cycle empêchait ensuite une seconde attribution, mais ne permettait
pas de reprendre les crédits inutilisés. **Il s'agit bien d'un défaut des droits,
pas seulement de l'affichage.** Aucun Super Like consommé depuis l'allocation et
aucun Boost inclus activé ne sont enregistrés pour ce compte.

Le cache d'autorisation sandbox dure deux minutes alors que Cron passe toutes
les cinq minutes : sa fraîcheur reste exigée pour une nouvelle allocation ; sa
simple expiration ne doit pas retirer un lot déjà acquis. Sa conservation vérifie
la dernière décision serveur, l'identité, l'email confirmé et l'état actif. Une
décision explicite de refus reste prise en compte. Le contrôle de nouvel achat
Google reste celui déjà validé, sans modification du runtime ou des secrets.

### Corrections effectuées

- Lot mensuel ancré au calendrier, avec attribution immédiate dans la transaction
  d'un changement d'abonnement vérifié ; Cron garde son rôle de rattrapage.
- Conservation séparée des crédits disponibles, utilisés et indisponibles,
  avec états disponible/suspendu/expiré/révoqué et journal des transitions.
  Une interruption suspend le reliquat ; une réactivation éligible du même cycle
  reprend uniquement ce reliquat. Les consommations ne sont jamais recréées.
- Sérialisation par utilisateur ; le worker ignore temporairement un utilisateur
  verrouillé plutôt que créer des interblocages entre comptes. Un trigger ciblé
  ne synchronise pas tous les autres utilisateurs.
- Report/expiration configurables existants conservés. Les sources Google,
  Apple, Stripe et manuelles suivent le même cycle ; annuels/prépayés continuent
  à recevoir leurs lots mensuels, sans double lot lors d'un chevauchement.
- Migration historique prudente : dépenses et activations connues sont déduites.
  Un historique multi-lots ambigu est marqué `recovery_review` et n'est pas
  recrédité automatiquement ; sa consommation n'est pas présentée comme prouvée.
- Espace Platinum : Boosts utilisés/restants, activation unitaire de 30 minutes,
  Super Likes inclus/indépendants/total réellement utilisable, prochaine allocation,
  rafraîchissement après achat et périodique. Aucun lancement simultané des quatre.
- Toggle automatique/prépayé, tri 1/3/6/12 mois, sélection incompatible remise à
  zéro, avertissement de bouquet inférieur/redondant. Prix Google, identifiants,
  Base Plans et Offer Tokens conservés. Produits ponctuels séparés en quatre groupes.
- Compteurs précis et progression sur les droits temporaires ; dates serveur
  converties une seule fois en heure locale, formats français et régionaux.
  Confirmation enrichie avec pays de résidence du Country Pass, mode et durée
  de l'abonnement, sans modifier les règles géographiques.
- Administration : recherche nom/email, filtres, identité, sandbox, statut stocké
  distinct de sa validité et du bouquet effectif. Attribution à durée personnalisée,
  motif serveur obligatoire et audit. Une fin d'attribution cible un seul ID manuel ;
  les abonnements indépendants et promotions ne sont pas remplacés.
- Historique financier : identité et nature événement/transaction explicites,
  déduplication par fournisseur/commande, référence catalogue indicative séparée
  du montant fournisseur. Sandbox et gratuité exclus du revenu ; un remboursement
  partiel sans montant net vérifié n'est pas compté comme revenu intégral.

La promotion officielle des trois mois VIP pour les 1 000 premiers comptes est
inchangée. Le VIP `temporary_feature_test`, sa provenance et son expiration
restent intacts. La seconde lecture confirme encore sa ligne inchangée depuis
sa création. Les décisions de géographie et le moteur de paiement Stripe/Apple/
Google n'ont pas été remplacés.

### Vérifications et limites réelles

- **60 tests Flutter**, dont le Toggle, les compteurs/dates, le détail Platinum
  et les régressions des contrôleurs natifs/fournisseurs/promotion/contact.
- **83 tests TypeScript existants** : aucune modification Edge nécessaire.
- **278 assertions SQL** : 271 de fonctionnement/régression et 7 de migration
  depuis des lots historiques ; migrations finales appliquées sur base locale.
- Concurrence réelle SQL locale : 16 workers ; 16 applications Cron/RTDN vérifiées ;
  12 activations du même identifiant ; activations distinctes limitées à quatre ;
  cumul d'un Boost payé avec un Boost inclus sans chevauchement.
- Audit distant en lecture seule : 15 preuves financières Google vérifiées avec
  HTTP 200, 23 RTDN traités et deux remboursements traités. Ces preuves existaient
  déjà ; aucun nouveau paiement ni appel de vérification d'achat déclenché ici.
- La recette Google réelle est celle annoncée par l'utilisateur ; les nouveaux
  comportements sont validés automatiquement en local, pas sur un nouvel APK.
- Les reconstructions ambiguës nécessitent une revue administrative. Les sources
  inconnues et les prix absents ne sont jamais inventés. Les tests ciblés ne
  constituent pas une nouvelle recette exhaustive de toutes les fonctionnalités.

L'analyse statique finale et la procédure opérationnelle figurent dans le guide.
L'environnement Docker a manqué d'espace : disque virtuel porté à 20 Go et réserve
ext4 abaissée de 5 % à 1 %, sans effacement. Le système de fichiers conserve sa
capacité antérieure d'environ 15 Go ; une maintenance hors ligne de l'environnement
local reste distincte de MapLov. Les données synthétiques restent uniquement
sur les bases locales dédiées.

### Fichiers de cette mission

- Nouvelles migrations : `202612080001_platinum_cycle_repair.sql`,
  `202612080002_billing_admin_final.sql`.
- Nouveaux helpers : `lib/services/billing_time.dart`,
  `lib/shared/widgets/billing_countdown.dart`.
- Client modifié : `lib/app.dart`, `lib/services/billing_presentation.dart`,
  `lib/services/maplov_repository.dart`, pages `google_play_plans_page.dart`,
  `subscription_management_page.dart`, `purchase_status_page.dart` et
  `admin_operations_page.dart`.
- Tests : `test/billing_final_test.dart`, `supabase/tests/billing_final_test.sql`,
  `platinum_legacy_repair_test.sql`, adaptations des tests maintenance/access et
  `tool/test_billing_maintenance_concurrency.py`.
- Opérations préparées : `supabase/maintenance/platinum_cycle_preflight_readonly.sql`,
  `supabase/maintenance/pause_platinum_allocations.sql` ; deux rapports actualisés.

**À livrer après autorisation :** les deux migrations puis le client. Aucune
fonction Edge à redéployer pour cette mission : les corrections de droits sont
installées par SQL et le moteur Edge existant les utilise déjà via ses RPC.
Ne pas relancer les migrations ni les déploiements de décembre 2 déjà validés.
Les commandes et le rollback sans suppression sont détaillés dans le guide.

## Déploiement autorisé du 2 décembre 2026

À la demande suivante de l'utilisateur, les éléments serveur en attente ont été
livrés au projet `heqkgexzlhdnmrkuikle` :

- Migration `202612010001_billing_display_evidence.sql` appliquée et enregistrée.
  Le dry-run final confirme que la base distante est à jour.
- `verify-store-purchase` v28, `google-play-rtdn` v9,
  `store-subscription-events` v28, `google-play-reconcile` v4,
  `billing-maintenance` v4 et `google-play-test-access` v4 sont actifs.
  Ce dernier partage le runtime livré, sans modification de son autorisation.
- Les réglages JWT existants sont conservés. Les routes Google refusent les
  requêtes non authentifiées avec HTTP 401, y compris l'ancienne route RTDN.
- Les comparaisons avant/après sont identiques pour les abonnements, soldes,
  promotion, achat sandbox et les cinq Cron. Les empreintes des 35 secrets sont
  inchangées. Aucune activation commerciale, modification Stripe/Apple ou
  attribution supplémentaire n'a été effectuée.
- La maintenance automatique de 12:15 UTC (07:15 à Toronto) est terminée avec
  HTTP 200, sans erreur Google/remboursement et sans allocation Platinum.
  Aucun achat n'était à retraiter pendant cette exécution ; les preuves de
  prix/consommation historiques attendent donc une prochaine relecture éligible.

Le CLI a signalé un échec de cache local pg-delta après l'application SQL ; la
présence de la table, de la migration enregistrée et le dry-run final confirment
que la migration elle-même a réussi. Aucun réglage Auth n'a été déployé : les
valeurs factices de hook utilisées pour valider la configuration locale du CLI
n'ont été transmises à aucun secret ni configuration distante.

La livraison Flutter reste distincte : aucun commit/push, déploiement Cloudflare
ou nouvelle compilation APK/AAB. L'utilisateur avait indiqué effectuer lui-même
le commit déclenchant Cloudflare ; aucun accès de publication Cloudflare n'est
configuré dans cette session.

## Premier achat réel de recette : audit et corrections locales

Les opérations de cette mission sont strictement locales, sauf les lectures de
contrôle Supabase. Aucun secret, droit, solde ou abonnement distant n'a été modifié.
Les activations historiques décrites plus bas ne sont pas de nouvelles opérations.

### Constats en lecture seule

- `super_likes_30` : un achat sandbox actif, un enregistrement de transaction,
  une allocation de 30 crédits et un événement de solde `+30`, portant le solde
  de 4 à 34. Aucune double attribution ; aucun remboursement enregistré.
- Achat enregistré le 1er décembre 2026 à 21:09, heure de Toronto
  (`2026-12-02T02:09:11Z`). Notification RTDN reçue et traitée une fois, sans erreur.
- Le registre indique la finalisation terminée (`needs_finalization=none`,
  `finalized_at` renseigné). Deux tentatives de finalisation ne constituent pas
  deux attributions. Le snapshot initial conserve la demande de consommation.
  Il ne contient pas de preuve Google relue après consommation : une nouvelle
  lecture directe du fournisseur n'a pas été réalisée, les identifiants restant
  exclusivement dans les secrets Edge et aucun déploiement n'étant autorisé.
- Montant et devise actuels non renseignés : aucun prix n'a été inventé.
- L'abonnement VIP manuel du compte n'a pas été modifié depuis le 21 juillet,
  bien avant l'achat. Son expiration reste le **18 décembre 2026 à 10:53:32 à
  Toronto** (`15:53:32Z`). Sa provenance stockée est explicitement
  `purpose=temporary_feature_test`, et le RPC existant ne le marque pas comme
  promotionnel. Cela contredit la provenance annoncée dans la demande : aucune
  conversion de ce droit administratif en offre de bienvenue n'a été effectuée.
  Le mécanisme de promotion, son seuil de 1 000 et toutes les dates sont préservés.

### Corrections réalisées

La confirmation distingue Super Likes, Boost, Pass national/international et
abonnements Plus/VIP/Platinum. Quantités, durée, expiration et solde proviennent
des droits réellement enregistrés pour l'utilisateur authentifié. En cas de
lecture impossible, aucun solde fictif n'est affiché.

Les offres de bienvenue identifiées par le RPC ou une provenance explicite
affichent les trois mois gratuits et leur origine ; les attributions manuelles
administratives restent distinctes. L'interface affiche l'expiration réelle et
« renouvellement non applicable » pour ces deux sources, sans action d'annulation.
Les abonnements payants gardent leurs actions de gestion. Le champ historique
`auto_renew_enabled` n'a pas été corrigé en base pour produire cet affichage.

Le tableau de bord Paiements existant reçoit des informations filtrées par un
RPC réservé aux administrateurs complets actifs : produit, quantité, commande,
date, fournisseur, statut, remboursement et environnement, avec états Google
de confirmation/consommation lorsqu'ils ont été relus. Sandbox et attributions
gratuites sont marqués non admissibles au chiffre d'affaires réel.

L'enrichissement facultatif serveur relit les états puis `orders.get` après la
finalisation existante. Il vérifie la correspondance commande/jeton/produit/
quantité/plan avant d'enregistrer la monnaie Google. Les prix client et catalogue
ne sont jamais une preuve financière. Un refus API, un prix absent ou une erreur
d'enrichissement ne changent ni le résultat de paiement ni les droits attribués.
Les informations financières restent privées ; aucun jeton ou reçu brut n'est
renvoyé au client administrateur. Les montants sandbox ne sont pas copiés dans
les anciennes colonnes de chiffre d'affaires.

Les noms, durées, prix de boutique et statuts sont présentés selon la langue
sélectionnée ; les catégories Google sans offre disponible sont masquées.

### Livraison ultérieure nécessaire — non exécutée

1. Revoir puis appliquer la seule nouvelle migration
   `202612010001_billing_display_evidence.sql` : table privée de preuves et deux
   RPC, sans mise à jour des abonnements, crédits ou promotions existants.
2. Redéployer les consommateurs du runtime partagé : `verify-store-purchase`,
   `google-play-rtdn`, `store-subscription-events`, `google-play-reconcile` et
   `billing-maintenance`, après la migration.
3. Livrer le client Flutter corrigé ultérieurement. Aucun APK/AAB n'a été recompilé.
4. Vérifier les permissions de lecture de `orders.get` avec le compte de service
   existant. Après livraison, une réconciliation ordinaire peut enrichir les
   achats historiques ; un 403/404 conserve un montant explicitement non vérifié.

Tests locaux : 62 tests Flutter, 83 tests TypeScript, contrôle Deno de 11 endpoints et 205 assertions
SQL (19 nouvelles et 186 de régression), dans une base locale avec rollback des
fixtures. L'analyse Flutter ne signale aucun problème.
Les tests couvrent notamment la non-régression des attributions, le refus des
preuves incohérentes, les accès non administratifs et la conservation intégrale
du VIP et des crédits indépendants.

## Activation sandbox limitée aux comptes vérifiés

Seul le secret `GOOGLE_PLAY_ALLOW_TEST_PURCHASES=true` a changé. Les achats
commerciaux restent désactivés, la maintenance reste active et les empreintes
des trois paramètres de téléphonie sont inchangées. Les mécanismes existants
de vérification et d'attribution sont conservés, sans développement supplémentaire.

Sur les trois adresses de licence communiquées, une seule correspond actuellement
à un compte Auth MapLov actif avec email confirmé ; ce compte est déjà autorisé
par le mécanisme propriétaire. Deux adresses sont absentes des emails canoniques
et des identités Auth, donc bloquées. La liste partagée existante et le propriétaire
ne permettent aucun compte extérieur aux trois testeurs demandés. Une adresse
manquante est déjà inscrite dans la liste ; la troisième en est absente et ne
peut être ajoutée sans élargir aussi l'exception téléphonique, ce qui est interdit.
Ces deux adresses ne sont donc pas présentées comme opérationnelles.

La vérification finale confirme le seul compte actuellement éligible et l'absence
de changement sur les autres secrets. Aucun compte créé ou email confirmé
artificiellement, achat, migration, publication, modification Stripe/Apple/VIP
ou commit/push automatique pendant cette configuration.

## Activation autorisée de la maintenance en production

Le script existant `supabase/maintenance/install_billing_jobs.sql` a installé le
seul Cron `maplov-billing-maintenance` (ID 6), toutes les cinq minutes. Les quatre
Cron préexistants sont préservés ; leurs identifiants, fréquences, commandes
comparées par empreinte et états actifs correspondent au relevé avant opération.
Les extensions Cron/Vault/pg_net et le worker pg_net actif ont été contrôlés.

Les deux entrées Vault nécessaires ont été créées par HTTPS avec paramètres SQL
liés ; la clé serveur actuelle reste en mémoire et dans Vault chiffré, sans être
affichée ou enregistrée localement. L'empreinte et l'acceptation HTTP correspondent
à la clé attendue par l'environnement Edge, différente de l'ancien JWT service_role.
Seul le secret Edge `BILLING_MAINTENANCE_ENABLED=true` a été ajouté ; les deux
interrupteurs d'achats Google restent absents et donc désactivés. Aucun code de
fonction, migration, promotion VIP, réglage Stripe ou Apple n'a été modifié.

Avant activation : zéro abonnement Platinum, zéro allocation mensuelle et zéro
achat/notification Google connu. Aucun crédit ou retrait de droits n'était donc
attendu. La politique d'expiration des lots reste inchangée (`expire`). Le seuil
VIP reste 1 000.

Première exécution planifiée confirmée le **28 novembre 2026 à 18 h 15 (Toronto)** :
Cron run **15096** `succeeded`, requête pg_net **2903**, HTTP **200**, aucun timeout.
Exécution métier `44dfb912-de36-4bf6-a0c8-ea6a02528bf3` terminée (`completed`) :
Google `completed=0, failed=0` ; remboursements `pages=1, scanned=0, completed=0,
failed=0` ; Platinum `checked=0, granted=0`. Le curseur de remboursement est
enregistré, sans erreur ni page restante ; les soldes inclus restent à zéro.
Les quatre autres tâches Cron sont toujours identiques et actives. Les rôles
clients n'ont aucun accès à `vault.decrypted_secrets`, et la commande du Cron
ne contient pas de clé en clair. Aucun blocage restant ou intervention manuelle
nécessaire pour cette activation ; aucun commit/push automatique.

Le diagnostic Google réussi (configuration, OAuth, 3/24/10) est une confirmation
de l'administrateur ; il n'a pas été recommencé pendant cette opération.

## Déploiement autorisé et effectué

Suite à la règle précisée pour le Jardin Secret, la migration
`202611270008_default_secret_album.sql` est également appliquée. Chaque nouveau
profil reçoit un album privé vide. Le rattrapage a créé neuf albums pour les neuf
comptes non supprimés qui n'en avaient pas : zéro compte éligible sans album après
application, onze albums au total et les trois photos historiques conservées.
Les albums existants ne sont ni renommés ni remplacés. Les quotas restent
inchangés et cet album compte dans le quota du compte. Aucune fonction Billing,
promotion, donnée de paiement ou configuration de secret n'est modifiée.
Validation locale : 226 assertions SQL de création et régression, sept tests
Flutter Jardin Secret et analyse statique propre. Le cas sans album du test RLS
historique cible désormais explicitement son album de fixture pour tenir compte
du nouvel album automatique. Le libellé français et les dernières corrections du
bouton vide attendent la publication du client par le commit de l'utilisateur.

À la demande « applique tous les déploiements en attente », les migrations
003, 004, 005, 006 et 007 ont été appliquées au projet existant
`heqkgexzlhdnmrkuikle`. L'historique distant confirme toutes les versions.
007 corrige uniquement les demandes d'accès aux albums verrouillés du Jardin
Secret ; les photos restent soumises au consentement et à leur expiration.

Sept fonctions ont été déployées : `verify-store-purchase`, `google-play-rtdn`,
`store-subscription-events`, `google-play-reconcile`, `billing-maintenance`,
`google-play-test-access` et `google-play-diagnostics`. Les paramètres de
vérification JWT existants sont conservés, y compris `verify-store-purchase=true`.
Les fonctions Stripe inchangées n'ont pas été redéployées.

Le précontrôle distant en lecture seule a confirmé les prérequis, les contraintes
validées, zéro période invalide/référence orpheline/prestataire incompatible et
zéro transition de niveau parmi les profils actifs. Les quatre abonnements
historiques sont conservés. Le seuil de promotion VIP reste 1 000 ; aucune
allocation Platinum ni tâche Billing n'a été exécutée. Les trois interrupteurs
serveur d'achats sandbox, d'achats commerciaux et de maintenance sont absents,
donc désactivés par défaut. Aucun secret n'a été modifié et aucun Cron installé.

Sauvegardes locales privées avant application :
`/private/tmp/maplov-before-billing-deploy-schema.sql` et
`/private/tmp/maplov-before-billing-edge/` pour les trois fonctions remplacées.
Le CLI a signalé un échec de son cache pg-delta après application ; l'historique
et les contrôles SQL distants confirment l'application effective des migrations.

Les contrôles HTTP sans authentification sont refusés : 401 sur six routes,
400 sur la route historique avec un corps vide invalide. La vérification OAuth
et du catalogue Google via une session administrateur reste à effectuer ; aucun
paiement réel ou appel d'achat n'a été utilisé pour le déploiement.
Le client Flutter attend le commit Cloudflare que l'utilisateur réalise lui-même,
conformément à sa consigne. Aucun commit/push, publication Play ou nouvel AAB.

Les sections suivantes documentent les validations locales antérieures au
déploiement ; leurs mentions « aucun déploiement » décrivent ces étapes historiques.

Derniers ajustements : le projet existant `heqkgexzlhdnmrkuikle` est désormais
accepté en mode Billing Test, avec autorisation des comptes imposée côté serveur.
Une seule migration supplémentaire, 006, est préparée. Validation locale :
**238 tests Flutter, 75 tests TypeScript et 219 assertions SQL réussis**.
Les sections Mission 1 et Mission 2 ci-dessous conservent leur contexte historique ;
les consignes actuelles de recette figurent dans le guide actualisé.
Aucun nouvel AAB, déploiement, secret modifié, migration distante ou paiement réel.

## Derniers ajustements avant déploiement

### Autorisation et préservation des droits

Le serveur réutilise les noms `MAPLOV_TEST_OWNER_USER_ID` et
`MAPLOV_TEST_ALLOWED_EMAILS`. L'UUID propriétaire ou un email explicitement listé
autorise la candidature ; Auth doit aussi confirmer cet email et le compte doit
être actif, non supprimé et non banni. La vérification s'effectue sur l'identité
Auth canonique, jamais sur un email, un prix ou un drapeau fourni par Flutter.
Les exceptions des comptes téléphoniques et leur helper existant restent inchangés.

Vérification initiale, restauration, RTDN, retries et réconciliation utilisent le
même moteur. La migration `202611270006_google_play_test_access.sql` ferme aussi
l'ancien point d'attribution SQL Google sandbox. Le cœur d'attribution devient
privé, sans permission d'appel direct, y compris pour `service_role`. Le wrapper
contrôle le propriétaire réel du reçu et les autorisations serveur.

Les attestations privées ont une validité de deux minutes et sont liées à l'email
canonique : SQL revérifie son identité et sa confirmation, ainsi que l'état du
compte. Le worker les rafraîchit avant toute nouvelle allocation Platinum sandbox.
Les crédits déjà acquis ne sont pas effacés lors du retrait de l'autorisation.
Un ancien reçu peut encore être remboursé ou révoqué même si les tests sont
globalement désactivés ; ce parcours peut seulement réduire ses droits existants,
sans renouvellement, réactivation, ajout de crédits ou suppression d'une source
indépendante. Les cas refusés sont visibles en revue RTDN/remboursements.

`GOOGLE_PLAY_COMMERCIAL_PURCHASES_ENABLED` est un verrou serveur supplémentaire,
absent ou faux par défaut. Les anciens achats commerciaux déjà liés restent
traitables pour restauration et suivi. Aucun simple dart-define ne permet une
nouvelle attribution commerciale ou sandbox refusée par le serveur.

### Flutter et diagnostic

Seule l'interdiction du projet existant a été levée dans `BillingTestConfig` ;
les contrôles d'URL/référence et de clé publique explicite restent présents.
Avant l'ouverture d'un nouvel achat, Flutter consulte `google-play-test-access`
avec sa session authentifiée. La restauration conserve son parcours existant et
reste soumise au même contrôle d'attribution serveur. Les achats commerciaux
restent désactivés par défaut.

Le bouton ajouté dans **Paiements** appelle `google-play-diagnostics`, réservé
aux administrateurs actifs avec email confirmé. Le diagnostic valide la structure
et l'identité du secret, obtient un OAuth neuf et effectue treize lectures ciblées
du catalogue `ca.maplov.app` : trois abonnements, leurs 24 base plans et dix
produits ponctuels, avec les options attendues et leur compatibilité historique.
Il renvoie des compteurs, identifiants publics, étapes et statuts HTTP, sans clé,
jeton, reçu ou corps d'erreur Google brut. Les non-administrateurs sont refusés
avant tout appel Google. La lecture du catalogue ne démontre pas les permissions
de vérification/remboursement d'un reçu réel : cette limite est explicite.
Le diagnostic n'a pas été exécuté à distance ; les secrets configurés ne peuvent
donc pas encore être déclarés valides par un test OAuth réel.

### Précontrôle des migrations et risques

001 et 002 sont déjà appliquées et les trois migrations en attente confirmées
précédemment sont 003, 004 et 005. Seule 006 est ajoutée par cette correction.
Aucune des cinq migrations précédentes n'a été réécrite pour cette livraison.
Le fichier `supabase/maintenance/billing_preflight_readonly.sql` prépare une
transaction de lecture seule terminée par ROLLBACK : historique, signatures des
fonctions et points d'adaptation, contraintes, colonnes, ACL/RLS et compteurs
historiques agrégés sans jetons ni informations personnelles.

Le précontrôle compare aussi l'ancien résolveur de base au nouveau, par transition
de niveau. Le nouveau résolveur considère toutes les sources encore valides,
y compris les sources non courantes, et exclut les périodes futures ; certains
comptes peuvent donc changer de niveau selon leurs données historiques.
Les contraintes de prestataires, périodes invalides, références orphelines et
anciens reçus sans environnement nécessitent une revue avant application.
Un abonnement Google historique sans environnement vérifié ne reçoit pas de
nouvelle allocation mensuelle tant que sa classification n'a pas été confirmée
par le parcours Google vérifié ; ses droits existants sont conservés.
Les fonctions adaptées par recherche de définition doivent correspondre aux
préconditions attendues. Aucun écart ne doit être réparé automatiquement.
La promotion VIP des 1 000 premiers comptes conserve ses fonctions et son seuil.

Le précontrôle a été exécuté avec succès sur la base Docker locale avant
migrations, uniquement. Les nombres et transitions réels de production restent
à consulter avant déploiement ; aucun résultat local ne prouve leur absence.
006 ne purge ni données ni droits historiques. Elle change les permissions et
la signature du RPC d'attribution : déployer les fonctions correspondantes avant
d'autoriser les tests, sinon les anciens appels échoueront de manière fermée.

### Validation des derniers ajustements

- Flutter complet : **238 réussis**, golden Profil conservé.
- TypeScript : **75 réussis**, dont 13 tests spécifiques d'accès et diagnostic.
- SQL local : **219 assertions**, dont 33 spécifiques et 186 de régression.
- Concurrence SQL : 16 vérifications identiques donnent un achat et cinq crédits ;
  huit revendications par un autre compte sont refusées. Les 16 allocations et
  12 activations identiques restent uniques ; les crédits inclus et payants se
  cumulent sans dépassement ni chevauchement.
- Précontrôle SQL : transaction de lecture seule exécutée localement, ROLLBACK.
- Analyse Flutter : aucun problème ; vérification Deno des onze endpoints Billing,
  dont les parcours Stripe et Apple préservés, réussie.
- Les commandes restantes, contrôles manuels et étapes de déploiement sont dans
  le [guide de configuration](docs/google_play_billing_setup.md).

Les bases de validation sont des copies Docker locales, sans achat ou compte
réel. Aucun appel Google authentifié, secret modifié, job activé, migration
distante, commit/push ou publication Play n'a été effectué pendant ces corrections.

## Audit initial et plan

Le worktree contient déjà les changements Platinum et le catalogue préparatoire
des échanges précédents (fichiers suivis modifiés et nouveaux fichiers non
suivis). Ils sont conservés ; aucune remise à zéro, aucun commit/push automatique.

Constats confirmés :

- `in_app_purchase` résolu 3.3.1, Android 0.5.5 et StoreKit 0.4.15.
- Les trois anciens identifiants seuls sont vérifiés ; le catalogue officiel
  24 forfaits / 10 produits existe côté Dart mais n'est pas raccordé.
- La vérification Google confirme l'abonnement avant le commit des droits.
- Le client ne sélectionne pas les base plans, confond résultat HTTP et
  attribution effective et ne gère pas les consommables Google.
- L'attribution d'un abonnement peut désactiver une autre source encore valide.
- Le rapprochement compte/achat et les événements concurrents nécessitent des
  contrôles supplémentaires.
- `google-play-rtdn` était absent localement. Après autorisation explicite,
  sa version déployée a été téléchargée en lecture seule dans un dossier
  temporaire. Authentification Google, identité, audience, package et abonnement
  correspondent aux valeurs fournies ; les vrais événements retournent 503.
- La promotion VIP validée offre trois mois gratuits aux 1 000 premiers comptes
  valides, conformément à la clarification de Marcel. Ni son seuil, ni ses
  fonctions, ni son fonctionnement n'ont été modifiés par Mission 2.
- Plusieurs autorisations SQL excluent encore Platinum malgré son ajout à l'enum.

Cohérence locale vérifiée : la référence liée dans `supabase/.temp/project-ref`
et l'URL par défaut de `lib/config/env.dart` ciblent `heqkgexzlhdnmrkuikle`, comme
l'endpoint RTDN fourni. Cela ne vérifie pas les secrets, les IAM ou le schéma distant.

Plan : catalogue backend strict et parsers vérifiés ; registre privé, attribution
atomique et idempotente, reprise ; RTDN mutualisé ; sélection et finalisation
Flutter ; héritage Platinum et coexistence des sources ; tests TS/SQL/Flutter,
build Android local ; documentation, configuration manuelle et rollback.

## Restrictions respectées

Aucune création d'infrastructure Google, de clé privée, d'autorisation IAM,
de secret de production ou de paiement réel. Aucun déploiement de migration ou
de fonction, aucune activation de produit et aucune publication Play. Le seul
accès de production autorisé pour cette mission est la lecture du code RTDN.

## Corrections réalisées et architecture finale

1. Catalogue backend strict : trois nouveaux produits, huit base plans chacun,
   dix extras/options, conservation des trois anciens identifiants. Prix, niveau,
   quantité et statut déclarés par Flutter ne sont jamais des preuves de paiement.
2. Lecture Google `subscriptionsv2` / `productsv2`, validation des périodes,
   base plans, options, quantités, environnement, propriétaire et jetons liés.
   Les événements sont des invitations à relire Google, pas des attributions.
3. Registre privé : jeton unique, identité obfusquée calculée depuis `auth.uid()`,
   verrou transactionnel, attribution et travail de finalisation atomiques.
   Les jetons ne sont pas renvoyés dans les réponses ni copiés dans les logs.
4. Confirmation/consommation seulement après attribution durable. Échec conservé
   pour reprise, relecture après une réponse de finalisation perdue, backoff et
   réconciliation périodique des achats connus. Aucun double crédit au retry.
5. RTDN principal conserve audience, signature RS256, issuer, email vérifié,
   package et subscription. Les notifications inconnues sont durablement mises
   en revue. Les erreurs de traitement donnent 503 et permettent le retry Pub/Sub.
   Le test de transport ne crée aucun droit. La route historique Google partage
   le moteur ; sa branche Apple reste disponible.
6. Boosts/Pass utilisent les durées et tables existantes ; les Super Likes sont
   attribués atomiquement et leurs dépenses affectées à des allocations privées.
   Un remboursement retire seulement les crédits Google encore disponibles et
   conserve les crédits provenant d'achats indépendants. La portion déjà dépensée
   est enregistrée pour revue sans solde négatif.
7. Le résolveur prend le meilleur droit encore valide, indépendamment des autres
   prestataires. Résiliation conserve les droits jusqu'à expiration ; un événement
   Google ne clôture ni Stripe, ni Apple, ni la promotion manuelle courante.
8. Platinum est ajouté aux contrôles de niveau, quotas Jardin secret 20/200/200,
   badges et droits de lecture. Discovery classe Platinum > VIP > Plus > Free,
   puis Boost et critères existants dans le niveau ; le curseur contient le niveau.
   Les wrappers photo, silhouette, filtres et blocages sont conservés.
9. Flutter Android charge les 13 Product IDs et sélectionne précisément les
   24 base plans avec leurs Offer Tokens, ou les dix produits ponctuels. Les prix
   affichés viennent de Play. File sécurisée de reçus, restauration, interruption,
   attente, annulation, double clic et vérification durable sont gérés.
   Les changements de plan utilisent `chargeFullPrice` ; les recharges prépayées
   du même produit suivent le parcours de recharge. Le serveur conserve l'expiration
   Google. Les nouveaux achats sont désactivés par défaut via le dart-define.
10. Apple conserve les identifiants historiques et la finalisation après commit.
    Les nouveaux achats utilisent l'UUID comme `appAccountToken`. Les reçus
    historiques sans association vérifiable sont refusés à une nouvelle attribution,
    pour éviter leur récupération sur un autre compte. Les reçus déjà liés restent
    restaurables. La vérification de propriétaire précède le retour idempotent SQL.

Les fonctionnalités de premier contact Platinum préparées précédemment ne sont
pas recréées : popup unique, conversation directe, lecture, réponse, ignorance
explicite et confidentialité du signalement ont été réutilisés et retestés.
L'absence de réponse n'est jamais une ignorance automatique. La fermeture de
l'envoi après ignorance reste une recommandation commerciale non ajoutée ici.

## Catalogue reconnu

Le Product ID identifie le bouquet ; le Base Plan ID identifie durée et type de
renouvellement ; l'Offer Token est obtenu dynamiquement de Play et n'est pas un
identifiant de catalogue fixe.

| Produit | Quatre renouvellements automatiques | Quatre prépayés |
| --- | --- | --- |
| `maplov_premium_plus` | `plus-monthly`, `plus-quarterly`, `plus-semiannual`, `plus-yearly` | `plus-prepaid-1m`, `plus-prepaid-3m`, `plus-prepaid-6m`, `plus-prepaid-12m` |
| `maplov_premium_vip` | `vip-monthly`, `vip-quarterly`, `vip-semiannual`, `vip-yearly` | `vip-prepaid-1m`, `vip-prepaid-3m`, `vip-prepaid-6m`, `vip-prepaid-12m` |
| `maplov_platinum` | `platinum-monthly`, `platinum-quarterly`, `platinum-semiannual`, `platinum-yearly` | `platinum-prepaid-1m`, `platinum-prepaid-3m`, `platinum-prepaid-6m`, `platinum-prepaid-12m` |

Legacy conservé : `maplov_plus_monthly` → Plus ; `maplov_elite_monthly` et
`maplov_vip_monthly` → VIP. Les autres identifiants externes restent dans leur
catalogue Stripe existant.

| Product ID | Purchase Option ID | Attribution par unité |
| --- | --- | --- |
| `boost_30min` | `boost-30min` | 1 800 secondes |
| `boost_3h` | `boost-3h` | 10 800 secondes |
| `boost_24h` | `boost-24h` | 86 400 secondes |
| `country_pass_24h` | `country-pass-24h` | 86 400 secondes |
| `country_pass_7d` | `country-pass-7d` | 604 800 secondes |
| `international_pass_24h` | `international-pass-24h` | 86 400 secondes |
| `international_pass_7d` | `international-pass-7d` | 604 800 secondes |
| `super_likes_5` | `super-likes-5` | 5 crédits |
| `super_likes_15` | `super-likes-15` | 15 crédits |
| `super_likes_30` | `super-likes-30` | 30 crédits |

## Fichiers et migrations

Fichiers créés pendant cette mission :

- `supabase/functions/_shared/google_play_catalog.ts`, `google_play_model.ts`,
  `google_play_processing.ts`, `google_play_runtime.ts`, `google_play_push.ts`,
  `store_verification_http.ts`, `google_play_test.ts`.
- `supabase/functions/google-play-rtdn/index.ts`,
  `supabase/functions/google-play-reconcile/index.ts`.
- `lib/services/native_billing_controller.dart`,
  `lib/pages/premium/google_play_plans_page.dart`.
- `test/native_billing_controller_test.dart`,
  `supabase/tests/google_play_billing_test.sql`,
  `tool/test_google_billing_concurrency.py`.
- `docs/google_play_billing_setup.md` et ce rapport.

Fichiers modifiés pendant cette mission, en conservant les changements locaux
antérieurs lorsqu'ils existaient :

- `supabase/functions/_shared/store_billing.ts`, `verify-store-purchase/index.ts`,
  `store-subscription-events/index.ts`, `supabase/config.toml`.
- `pubspec.yaml`, `pubspec.lock` : dépendance Android directe `^0.5.5`, sans mise à
  niveau des versions résolues `in_app_purchase` 3.3.1 / Android 0.5.5 / StoreKit 0.4.15.
- `.gitignore` : exclusion du cache généré `android/.kotlin/` apparu au build.
- `lib/services/purchase_service.dart`, `lib/services/maplov_repository.dart`,
  `lib/services/locale_service.dart`, `lib/models/user_profile.dart`, `lib/app.dart`.
- `lib/pages/premium/premium_page.dart`, `purchase_status_page.dart`,
  `subscription_management_page.dart`, `lib/pages/profile/public_profile_page.dart`,
  `lib/config/commercial_catalog.dart`.
- `test/widget_test.dart`, `supabase/tests/discover_pagination_test.sql`,
  `supabase/tests/external_billing_test.sql` : plateforme iOS du comparatif historique,
  fixture photo visiteur, assertions de classement/curseur, inspection administrateur
  après appels serveur. Aucun golden n'a été actualisé.
- `docs/external_payments_setup.md`, `docs/commercial_catalog_v2.md`.

Nouvelles migrations, préparées uniquement en local :

| Migration | Contenu |
| --- | --- |
| `202611270003_google_play_billing.sql` | Identités, achats et inbox privés ; attribution idempotente ; allocations de crédits ; consommation suivie ; finalisation et retry ; réutilisation du ledger ponctuel existant |
| `202611270004_platinum_billing_entitlements.sql` | Résolution des sources indépendantes ; héritage Platinum ; contraintes/RLS/quotas/badge ; Discovery et curseur ; propriétaire legacy ; verrou de cumul commun aux prestataires ; permissions checkout authentifié |

Les migrations Platinum `202611270001` et `202611270002`, les modèles/widgets de
contact, tests et documents associés préexistaient dans le worktree. Elles sont
des prérequis, pas des modifications de schéma réalisées en production ici.
Les migrations nouvelles comportent une transaction et ne suppriment aucune
table ni donnée. Certaines fonctions et contraintes existantes sont remplacées
de manière additive ; elles doivent être appliquées une fois par le migrateur.
La migration Discovery refuse de continuer si elle ne reconnaît pas le moteur.

## Validation initiale — Mission 1

Les appels Google/Apple sont simulés dans les tests. SQL utilise de vrais appels
PostgreSQL avec snapshots fictifs, dans des bases Docker dédiées
`maplov_google_billing_*`. Aucune transaction Google réelle n'a été effectuée.

| Vérification | Résultat |
| --- | --- |
| TypeScript Deno | **48/48 passent** : 24 plans, 10 extras, legacy, états, finalisation, RTDN et sécurité HTTP/JWT |
| `deno check` | **8 endpoints passent**, incluant les quatre endpoints externes/Stripe existants |
| SQL Google Play | **62/62 passent** : grants, propriétaire, idempotence, crédits, remboursements, états, liens, coexistence Apple/Stripe/promotion |
| SQL Store historique | **8/8 passent** |
| SQL paiements externes | **19/19 passent** après correction de l'inspection de fixture et restriction du grant PUBLIC du RPC d'annulation |
| SQL premier contact Platinum | **35/35 passent**, y compris blocage et confidentialité du signalement |
| SQL Discovery | **13/13 passent**, filtre avant pagination, photo, blocage, ordre des quatre niveaux et curseur sans chevauchement |
| Concurrence SQL réelle | **16 requêtes simultanées** → un achat et cinq crédits ; **8 tentatives simultanées d'un autre compte refusées** |
| Suite Flutter complète | **231 passent, 1 échec** : golden « Play Store Profile screenshot », écart préexistant de 15,02 % / 42 168 pixels ; image de référence non modifiée |
| Tests du contrôleur natif inclus dans la suite | **9/9 passent**, catalogue 34 offres en JPY, token, protection double clic, attente/annulation, vérification durable, reprise, isolation compte, finalisation et Apple |
| Format Dart | Fichiers modifiés vérifiés ; aucun changement requis au dernier passage ciblé |
| Format Deno | **9 nouveaux fichiers vérifiés** après formatage |
| Analyse statique finale `dart analyze` | **Aucun problème** après correction de l'avertissement de style ; le premier `flutter analyze` avait identifié ce seul avertissement |
| AAB release local | **Réussi**, `build/app/outputs/bundle/release/app-release.aab`, 91 478 340 octets, généré le 27 novembre à 15:53 ; nouveaux achats Google désactivés par défaut |
| Signature du nouvel AAB | **Vérifiée après demande de signature locale** : `maplov-google-billing-local-signed-20261127.aab`, 91 521 682 octets ; certificat d'upload identique au précédent AAB signé et contenu applicatif préservé |
| Revue du diff et `git diff --check` | Réalisées ; modifications antérieures conservées, aucun commit/push |

La première tentative AAB a échoué parce que tests et build régénéraient
simultanément les plugins Android. Une tentative suivante a été arrêtée sur une
lecture bloquée dans aapt2 ; la récupération locale des ressources générées a
permis la réussite du build final, en 586 secondes. Aucun paramètre fonctionnel
Android n'a été changé pour contourner ces attentes de fichiers. Les derniers
tests Flutter ont été exécutés seuls. La sortie initiale `app-release.aab` reste
non signée et conservée. Après la demande de signature locale, une copie a été
signée avec la clé d'upload existante et son mot de passe du Trousseau macOS,
sans changer la clé, les secrets de configuration ou les fonctionnalités.
Aucun AAB n'a été envoyé à Google Play ou à un autre service de publication.
Le message final de Flutter a sélectionné le nom d'un ancien AAB déjà présent
dans le dossier ; le fichier neuf a donc été identifié séparément par son nom
standard `app-release.aab`, sa taille et sa date. Les anciens artefacts ont été conservés.

Artefact signé :
`build/app/outputs/bundle/release/maplov-google-billing-local-signed-20261127.aab`.
`jarsigner -verify` confirme la signature. Le certificat correspond au précédent
`maplov-1.0.3+3-signed.aab`, et les tailles/CRC de toutes les entrées originales
du bundle sont inchangés ; seules les métadonnées de signature JAR sont ajoutées.

- SHA-256 AAB : `c4e5603165c2e9b6fe7015f917a24e6bca9d13f85ba9ecfa82d3a5d8cdc3129e`.
- SHA-256 certificat d'upload : `90:E3:76:A4:09:0E:2C:C1:7E:E7:9A:8C:E6:7C:C3:6D:73:6D:2F:2B:4A:CB:78:3A:76:7C:5D:17:2E:F5:81:FA`.

La signature seule ne modifie pas le code compilé : les nouveaux achats Google
restent désactivés par défaut. Le mot de passe a été transmis aux outils de
signature uniquement dans l'environnement du processus, sans affichage ni fichier
de secret. Aucune clé privée n'a été générée ou remplacée.

Les tests couvrent refus/pending/grâce/suspension/expiration par snapshots et
mapping d'états ; ils ne simulent pas toutes les interactions de l'interface
système Google Play. Le scénario promotion crée explicitement un droit manuel
VIP de trois mois ; il vérifie la conservation du droit attribué sans modifier
le mécanisme d'éligibilité de la promotion validée des 1 000 comptes.

Commandes de vérification reproductibles depuis le dépôt :

```sh
dart analyze
flutter test
deno test supabase/functions/_shared/google_play_test.ts
deno check supabase/functions/verify-store-purchase/index.ts supabase/functions/store-subscription-events/index.ts supabase/functions/google-play-rtdn/index.ts supabase/functions/google-play-reconcile/index.ts
python3 tool/test_google_billing_concurrency.py --database maplov_google_billing_final_20261127
flutter build appbundle --release
```

Le script de concurrence exige le conteneur Docker local et refuse toute base
dont le nom ne commence pas par `maplov_google_billing_`. Les tests pgTAP sont
dans `supabase/tests/` ; les exécuter uniquement sur une base locale/recette où
les migrations ont été appliquées. Leurs fixtures sont annulées par `ROLLBACK`.
Le script de concurrence conserve ses données fictives dans sa base isolée.
Ne pas exécuter simultanément le build Android et les tests Flutter.

## Configuration, déploiement et rollback

Le guide [google_play_billing_setup.md](docs/google_play_billing_setup.md) fournit
les valeurs publiques exactes, la liste des secrets, les commandes de revue et
de déploiement, la procédure de recette Play et le rollback sans suppression de
droits. Aucun secret réel n'est écrit dans ce rapport.

La clé du compte de facturation n'est pas configurée par cette mission. Le code
attend `GOOGLE_PLAY_SERVICE_ACCOUNT_JSON`. Configuration manuelle et autorisation
requises ; la fédération d'identité sans clé reste un adaptateur futur. Le compte
Push est distinct et n'a pas besoin d'une clé privée fournie à l'application.

La reprise utilise désormais le job serveur `billing-maintenance`, qui réutilise
le moteur de `google-play-reconcile`. Son modèle d'installation Cron est préparé
mais non exécuté ; aucun job ni changement Pub/Sub/IAM n'a été activé.
Les achats de test sont refusés par défaut ; utiliser un environnement Supabase
de recette distinct avec `GOOGLE_PLAY_ALLOW_TEST_PURCHASES=true`.

Rollback : désactiver les nouveaux achats dans le client, conserver registres,
droits et worker de finalisation, corriger par migration additive. Ne pas revenir
au backend ancien qui confirmait avant attribution, ni au résolveur masquant les
sources indépendantes. Sauvegarder les définitions déployées avant le futur
déploiement. Ne pas supprimer `platinum`, les tables privées ou les achats pour
effectuer un rollback. Voir la procédure détaillée du guide.

## Limites et travail manuel restant

- Recette Google Play réelle, pistes internes, licence testeur, signatures,
  régions, prix, produits accessibles et changements/recharges : **non exécutés**.
  L'intégration bout en bout ne peut pas être déclarée validée avant cette recette.
- La copie locale est désormais signée et vérifiée. Pour les prochaines
  compilations, fournir le mot de passe existant depuis le Trousseau et exiger
  `MAPLOV_REQUIRE_RELEASE_SIGNING=true`, conformément à la checklist Android,
  afin d'éviter une nouvelle sortie non signée. Aucune configuration secrète
  persistante n'a été modifiée.
- Recette réelle Apple/Stripe et builds iOS/Web : non exécutés dans cette mission.
  Les endpoints externes ont été vérifiés statiquement et le ledger testé en SQL.
- L'historique Google conserve commande, produit, état et périodes vérifiés.
  Montant et devise ne sont pas inventés à partir du prix client ; un rapprochement
  comptable détaillé via les données de commandes Google reste à ajouter si requis.
- L'API Flutter Android installée n'expose pas l'identifiant d'option des offres
  ponctuelles multiples. Le client accepte uniquement un produit à offre ponctuelle
  unique ; le backend vérifie strictement l'option officielle. Plusieurs options
  sur un même produit sont refusées à l'affichage et demanderaient un adaptateur SDK.
  Le getter `offerToken` du plugin concerne les abonnements : vérifier en recette
  que chaque option ponctuelle unique est compatible avec son parcours natif.
- Le balayage `voidedpurchases.list` est désormais implémenté, paginé, persistant
  et dédupliqué, avec remboursements partiels demandés. Google limite cette API
  aux 30 derniers jours ; un arrêt plus long demande un rapprochement manuel.
  L'état et la quantité remboursée relus chez Google déterminent les droits,
  sans déduire plusieurs fois les quantités de pages qui se chevauchent.
- Le balayage peut découvrir un remboursement absent du registre puis identifier
  son achat chez Google. L'association à un compte reste obligatoire ; les cas
  non vérifiables vont en revue. Les achats actifs jamais reçus par RTDN et non
  remboursés nécessitent toujours une restauration native.
- Événements inconnus et demandes de revue de remboursement : inbox privée en
  état `review`, sans modification arbitraire des droits. Consultation intégrée
  à l'écran administrateur Paiements. Les alertes externes de production restent
  à configurer manuellement.
- Les crédits déjà dépensés puis remboursés sont tracés ; aucune dette n'est
  prélevée automatiquement sur un autre achat. Politique de traitement manuel à valider.
- Un remboursement de créneau Boost/Pass ne déplace pas les créneaux suivants,
  afin de ne pas modifier des avantages indépendants. Un intervalle sans avantage
  peut donc apparaître avant le prochain créneau cumulé.
- La promotion VIP des 1 000 comptes est préservée telle que validée. Aucune
  nouvelle règle de promotion n'est introduite.
- L'allocation automatique Platinum est implémentée mais son activation serveur,
  l'installation Cron et la recette réelle restent manuelles et non effectuées.
- Le catalogue Stripe v2/prépayé reste un brouillon hors ligne ; le checkout Stripe
  existant garde ses identifiants et prix, sans nouvelle commercialisation Platinum.
- Les prix Android sont localisés par Play ; certains nouveaux textes produit
  disposent d'une traduction française mais la recette complète de traduction
  dans toutes les langues n'a pas été effectuée.
- La suite Flutter est désormais entièrement verte. La seule référence Profil
  a été actualisée après comparaison visuelle, sans changer l'écran ni la tolérance.

## Tableau final de statut

Ces statuts décrivent le code local ; `TESTED` signifie test automatisé local,
jamais un paiement réel ni une publication.

| Élément | Statut | Portée |
| --- | --- | --- |
| 24 plans / 10 extras backend | TESTED | Parsers stricts, tests catalogue et attribution SQL |
| Sélection des plans et prix Android | TESTED | 34 offres et devise JPY simulées |
| Attribution atomique, propriétaire, retries | TESTED | SQL réel et concurrence locale |
| Finalisation après commit | TESTED | Échecs réseau/DB simulés, reprise sécurisée |
| RTDN principal et compatibilité des routes | TESTED | JWT signés localement et callbacks simulés |
| Remboursements crédits et durées | TESTED | Crédits non dépensés et droits indépendants préservés |
| Coexistence Google / Apple / Stripe / promotion | TESTED | Scénarios SQL sur droits déjà attribués |
| Platinum, privilèges et classement Discovery | TESTED | SQL, badges et modèles ; recette magasin restante |
| Nouvel écran Android et file locale sécurisée | IMPLEMENTED | Achat désactivé par défaut |
| Secrets, ordonnanceur et monitoring | MANUAL CONFIGURATION REQUIRED | Aucun changement de production |
| Signature release Android locale | TESTED | Copie signée, signature et certificat vérifiés, contenu applicatif inchangé ; publication non effectuée |
| Promotion VIP trois mois / 1 000 comptes valides | TESTED | Seuil conservé ; aucune fonction ni règle de promotion modifiée |
| Recette Play/Apple/Stripe réelle | MANUAL CONFIGURATION REQUIRED | Aucun paiement ni publication réalisés |
| Options multiples d'un extra | PARTIALLY IMPLEMENTED | Backend strict ; client seulement offre unique |
| Balayage des remboursements manqués | TESTED | Pagination, reprise, déduplication, snapshot fournisseur ; limite Google de 30 jours |
| Allocations mensuelles Platinum | TESTED | 4 crédits Boost de 30 minutes + 30 Super Likes ; expiration/report configurables |
| Supervision dans Paiements | TESTED | Rôles vérifiés en SQL, erreurs/remboursements/RTDN/allocations/jobs sans reçus bruts |
| Tâches périodiques | MANUAL CONFIGURATION REQUIRED | Code et modèle Cron prêts, interrupteur serveur désactivé, aucun Cron installé |
| Configuration de recette Mission 2 | TESTED | Garde anti-backend commercial remplacée par le contrôle serveur dans les derniers ajustements |
| Fédération d'identité backend sans clé | NOT IMPLEMENTED | JSON de compte de service attendu |
| Checkout Stripe v2 / Platinum web | NOT IMPLEMENTED | Brouillons conservés, checkout historique préservé |
| Publication et déploiement de cette mission | NOT IMPLEMENTED | Interdits par la demande, commandes documentées |

## Checklist avant production

- [ ] Revoir diff, migrations et permissions ; confirmer le projet Supabase cible.
- [x] Préserver la promotion validée et implémenter les avantages mensuels.
- [x] Contrôler visuellement et résoudre le golden Profil.
- [ ] Configurer l'authentification serveur par canal sécurisé après autorisation.
- [ ] Appliquer les migrations au projet existant après revue du précontrôle et autorisation ; recette limitée aux comptes autorisés côté serveur.
- [ ] Effectuer la recette Play complète, puis régressions Apple/Stripe.
- [ ] Configurer reprise, monitoring, revue des remboursements et alertes.
- [ ] Vérifier offres uniques, prix locaux, signature et disponibilité régionale.
- [ ] Sauvegarder code déployé et définitions SQL ; répéter le rollback sans perte.
- [ ] Obtenir l'autorisation explicite de déployer et de commercialiser.

Les [références officielles](docs/google_play_billing_setup.md#références-techniques)
utilisées concernent les API v2, les RTDN et le cycle de finalisation Google.

## Mission 2 — fonctionnalités manquantes finalisées localement

Cette livraison ajoute uniquement la migration
`202611270005_billing_maintenance.sql`. Les migrations et les parcours déjà
validés ne sont pas rejoués sur une base distante. Les tests utilisent des copies
Docker locales `maplov_google_billing_mission2_*` ; aucun compte réel n'est modifié.

### Avantages mensuels

- Quatre crédits Boost de **1 800 secondes** et trente Super Likes par mois.
  Un Boost est activé à la demande dans « Mon abonnement et mes achats » et
  s'insère dans la file des Boosts existants sans remplacer un achat.
- Les cycles sont des mois calendaires ancrés, calculés en UTC ; les durées de
  facturation 1/3/6/12 mois et les prépayés ne changent pas la quantité mensuelle.
  Pour les membres déjà Platinum lors du déploiement, le premier cycle commence
  au plus tôt à la date d'effet de la nouvelle fonctionnalité. Aucun ancien
  mois antérieur à cette activation n'est offert rétroactivement.
- Une clé unique compte/ancre/cycle et le verrou existant du compte empêchent
  les doublons, y compris lors de chevauchements Google/Stripe/Apple, renouvellements
  et extensions. Une résiliation conserve les droits jusqu'à l'échéance effective.
- La politique par défaut `expire` retire seulement les unités incluses encore
  inutilisées à la fin du cycle ou du droit Platinum. La politique `carry` reporte
  les unités acquises, y compris après la fin de l'abonnement, sans nouvelles
  allocations après son expiration. Le choix se fait dans Paiements et s'applique
  aux **futures allocations** ; les règles des lots déjà attribués sont conservées.
- Les Super Likes inclus sont consommés avant les allocations payantes. Les
  remboursements Google continuent à retirer uniquement leurs unités payantes
  non dépensées. Les Boosts déjà activés ne sont pas annulés par l'expiration
  d'un lot d'avantages inutilisés.
- Un retard du worker rattrape les cycles encore utilisables : les lots expirés
  ne sont pas crédités en politique `expire`, tandis que `carry` permet le rattrapage.
  Le traitement est borné à 100 comptes et 24 cycles par compte/appel ; les
  pointeurs persistants permettent aux appels suivants de terminer un retard.

### Remboursements et tâches

`google_play_voided.ts` utilise `type=1` et
`includeQuantityBasedPartialRefund=true`. La fenêtre initiale couvre près de
30 jours, puis les fenêtres suivantes se chevauchent de 24 heures. Un bail de
trois minutes réserve le scanner. Chaque page et son curseur sont enregistrés
dans une même transaction avant la progression. Une erreur conserve le curseur ;
un jeton de page devenu invalide redémarre la fenêtre sans perdre les événements
déjà dédupliqués. Les erreurs de relecture des achats ont aussi un backoff et
apparaissent dans la supervision.

Le job `billing-maintenance` réutilise le moteur existant pour les confirmations,
consommations et notifications, puis traite les remboursements et les allocations.
Il exige le Bearer serveur exact et `BILLING_MAINTENANCE_ENABLED=true`, absent par
défaut. Les tâches peuvent être sélectionnées individuellement. Les budgets de
temps laissent les travaux restants dans leurs files durables. Les exécutions
interrompues sont identifiées à la prochaine invocation.

`supabase/maintenance/install_billing_jobs.sql` est un modèle manuel, pas une
migration : son exécution sans opt-in est refusée avant tout appel Cron. Il
utilise Vault et propose un appel toutes les cinq minutes. Aucun job n'a été installé.

### Supervision et Profil

L'écran administrateur **Paiements** existant contient désormais la consultation
des erreurs d'achat, remboursements, notifications en attente/revue, allocations
et dernières tâches. Le RPC exige un administrateur complet actif ; les tables
privées restent inaccessibles aux clients. Ni jeton d'achat, JWT, secret, corps
RTDN brut ni jeton de pagination n'est renvoyé au tableau de bord.

Le golden Profil de Mission 1 était antérieur à la pastille de vérification et
à la disposition actuelle des contrôles déjà validés. Les images maître/actuelle
ont été comparées visuellement, puis seule `05_profile.png` a été régénérée et
revérifiée. Aucun fichier de l'écran Profil ni seuil de tolérance n'a été modifié.

### Fichiers Mission 2

Créés : migration `202611270005_billing_maintenance.sql`,
`supabase/functions/_shared/google_play_voided.ts`, `billing_maintenance.ts`,
`billing_maintenance_test.ts`, `supabase/functions/billing-maintenance/index.ts`,
`supabase/maintenance/install_billing_jobs.sql`, `supabase/tests/billing_maintenance_test.sql`,
`tool/test_billing_maintenance_concurrency.py`, `lib/config/billing_test_config.dart`,
`test/billing_test_config_test.dart`, `config/google_play_test.dart-define.example.json`.

Modifiés : `_shared/google_play_processing.ts` (suivi des erreurs et budget optionnel),
`supabase/config.toml`, `lib/config/supabase_config.dart`, `lib/app.dart`,
`lib/services/maplov_repository.dart`, `lib/pages/admin/admin_operations_page.dart`,
`lib/pages/premium/subscription_management_page.dart`,
`test/native_billing_controller_test.dart`, `docs/play_store/screenshots/05_profile.png`
et les deux rapports demandés. Aucun package, catalogue de produits ou code de
promotion n'a été remplacé.

### Validation finale Mission 2

| Contrôle | Résultat réel |
| --- | --- |
| Flutter complet, golden Profil inclus | **237/237 passent** |
| Analyse Flutter | **Aucun problème** |
| TypeScript | **62/62 passent**, dont 14 nouveaux tests de maintenance |
| Deno check | **9 endpoints passent**, Stripe et Apple compris |
| SQL | **49 nouveaux + 137 de régression = 186 assertions passent** |
| Allocations concurrentes | **16 workers → un seul lot de 4 Boosts / 30 Super Likes** |
| Activation concurrente idempotente | **12 requêtes → un seul Boost de 30 minutes** |
| Activation distincte et cumul | Dépense limitée à quatre crédits ; Boost payé et inclus empilés sans chevauchement |
| Installation Cron par défaut | Refus attendu avant création de tâche |
| Suppression de compte | Cascade des nouveaux lots/Boosts testée sans conflit de clés étrangères |
| Recette Play réelle / secrets / déploiement | Non exécutés, conformément aux restrictions |
| Nouvel AAB | Non compilé, conformément aux restrictions |

La configuration de test et les limites du plugin sont décrites dans le
[guide mis à jour](docs/google_play_billing_setup.md#mission-2--activation-manuelle-ultérieure).
Le plugin Android 0.5.5 accepte le parcours ponctuel unique compatible avec
l'ancien flux, mais n'expose pas l'Offer Token ponctuel ni le choix d'option :
chaque option configurée doit être l'option d'achat unique compatible. Le test
rejette plusieurs offres ambiguës. La vérification effective de cette configuration
Play Console, des pays/prix et du paiement système reste une étape de recette
manuelle, sans paiement réel. La commercialisation reste désactivée par défaut.
