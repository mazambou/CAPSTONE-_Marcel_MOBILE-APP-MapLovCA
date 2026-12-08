# Google Play Billing : préparation locale et recette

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

Le catalogue Android comprend 24 forfaits et 10 achats ponctuels. Mission 2 ajoute
les allocations Platinum, les remboursements manqués et la maintenance serveur,
tous préparés localement, avec les tâches désactivées par défaut. Aucune
commercialisation ni opération de production n'est autorisée par ce document.
Voir le [rapport de validation](../MAPLOV_GOOGLE_PLAY_BILLING_IMPLEMENTATION_REPORT.md).
Stripe conserve son catalogue et ses interrupteurs existants.

## Complément 13 — livraison Discovery préparée

La migration locale `202612080003_discovery_verified_tiebreak.sql` complète les
migrations 0001/0002 en attente ; aucune n'est appliquée à distance pendant ce
complément. Le prochain dry-run autorisé doit donc présenter ces trois fichiers,
sauf si d'autres changements ont été autorisés entre-temps.

Aucun déploiement Edge n'est nécessaire. Livrer ensuite le client pour le popup
FR/EN. Les profils déjà vérifiés sont exempts ; le choix de vérifier utilise le
parcours existant, le choix d'ignorer conserve la navigation normale.

Les recherches fraîches utilisent le nouveau départage serveur, après toutes
les priorités existantes. Les listes déjà paginées conservent leur ancien ordre
jusqu'au prochain rafraîchissement. Les filtres, droits et limites 20–40 ne changent
pas. Les tests parcourent 44 profils en plusieurs pages, avec chaque protocole.

Pour un rollback éventuel, préparer une migration compensatoire rétablissant le
moteur précédent et rafraîchir les listes clientes ; ne supprimer ni profil ni
donnée de vérification. La procédure de pause des allocations Platinum ci-dessous
ne concerne pas ce changement de classement.

Validation de ce complément : 12 tests Flutter ciblés, 25 assertions Discovery,
283 assertions SQL de régression au total, analyse statique sans problème.

## Mission finale — préparation du 8 décembre 2026

Statut : **corrections locales, pas de livraison autorisée**. Les déploiements
historiques plus bas ne concernent pas cette mission.

L'anomalie Platinum est confirmée côté base : le premier lot créé le 7 décembre
à 22:20 expirait à 22:23 malgré les renouvellements jusqu'à 22:53. Les crédits
étaient retirés à 22:25, puis l'unicité mensuelle bloquait leur récupération.
Voir le rapport pour les preuves et les champs concernés.

### Éléments nouveaux uniquement

1. `202612080001_platinum_cycle_repair.sql` : cycles, disponibilité effective,
   suspension/réactivation du reliquat, consommation et audit séparés, attribution
   immédiate et rattrapage Cron, reprise prudente des anciens lots.
2. `202612080002_billing_admin_final.sql` : vues administratives protégées,
   identité/recherche/statut effectif, attributions indépendantes auditées à durée
   personnalisée, historique financier sans double comptage.
3. Client Flutter : espace Platinum, Toggle et groupes, avertissements, durée
   restante précise/progression, dates localisées et confirmations enrichies.

Aucun secret à ajouter, aucune activation commerciale, aucun nouveau Cron.
**Aucun déploiement Edge nécessaire** : aucun de leurs fichiers n'a changé.
Les identifiants des produits et offres Google et la sélection de pays existante
restent intacts. La publication du client est indépendante de ces migrations.

### Vérification avant autorisation

Exécuter en lecture seule `supabase/maintenance/platinum_cycle_preflight_readonly.sql`
dans une session SQL administrateur. Examiner les lots multiples et les dépenses
historiques : les cas ambigus resteront bloqués pour revue, sans recrédit arbitraire.
Comparer les lignes VIP administratives/promotionnelles et les crédits indépendants
avant/après. À ce jour le compte audité est revenu au VIP ; le solde de production
est resté à 34 pendant cette mission. Aucune réparation distante n'a été faite.

Commandes préparées, **non exécutées ici** :

```sh
cat supabase/.temp/project-ref
supabase migration list --linked
supabase db push --linked --dry-run
# Après revue et autorisation, seulement les deux migrations 202612080001/0002 :
supabase db push --linked
```

Le projet attendu est `heqkgexzlhdnmrkuikle`. Stopper si le dry-run annonce d'autres
migrations inattendues. Si le CLI exige des variables de configuration locales,
réutiliser la procédure locale existante ; ne pas pousser la configuration Auth
ou modifier les secrets pour lancer une migration. Ne compiler ni publier le
client avant l'autorisation distincte prévue par la mission.

Après livraison SQL autorisée : vérifier le Cron existant, les réponses HTTP et
les lots, puis une souscription/renouvellement de recette avec un testeur autorisé.
Le changement doit rendre 30 crédits inclus effectivement utilisables, additionnés
au solde indépendant ; une reprise dans le même cycle ne récupère pas les unités
consommées. Les Boosts restent activés individuellement pour 30 minutes.

### Rollback sans suppression

En cas de problème, revenir au client stable. Ne supprimer ni lots, événements,
consommations, crédits achetés ou lignes de migration. L'ancien expireur ne doit
pas être réinstallé : il recréerait précisément l'anomalie observée.

Pour suspendre seulement les nouvelles allocations et l'attribution immédiate,
préparer une session SQL de production approuvée. L'opt-in ci-dessous est
obligatoire, puis exécuter `supabase/maintenance/pause_platinum_allocations.sql`
dans **la même session** :

```sql
SET maplov.allow_platinum_pause = 'on';
-- Exécuter ensuite le contenu du fichier pause_platinum_allocations.sql.
```

Alternative psql avec un service de connexion déjà configuré et protégé :

```sh
psql 'service=maplov-prod' -v ON_ERROR_STOP=1 \
  -c "SET maplov.allow_platinum_pause = 'on'" \
  -f supabase/maintenance/pause_platinum_allocations.sql
```

Aucun secret ne doit apparaître dans cette commande. Ce rollback conserve les
files de remboursements et les autres automatisations ; il gèle les allocations,
sans annuler les crédits déjà acquis. La reprise nécessite une migration
compensatoire rétablissant le wrapper validé et le trigger. Ne pas rejouer les
fichiers complets 0001/0002 sur un schéma déjà migré.

### Validation effectuée

60 tests Flutter, 83 tests TypeScript, 278 assertions SQL et cinq scénarios de
concurrence passent. L'analyse statique finale ne signale aucun problème.
Les tests SQL utilisent des bases Docker dédiées ; les sept tests de reprise
historique installent la nouvelle migration sur des fixtures préexistantes.
Les autres scénarios SQL sont transactionnels avec rollback.

Ces résultats ne prétendent pas remplacer une nouvelle recette sur téléphone.
La recette Play précédemment réussie est celle rapportée par l'utilisateur.
Aucun APK/AAB ni paiement nouveau n'a été produit pendant ces corrections.

## Corrections après le premier achat sandbox — 2 décembre 2026

**État après autorisation de déploiement :** la migration de preuves et les six
fonctions partageant le runtime sont maintenant livrées sur
`heqkgexzlhdnmrkuikle`. Le dry-run final ne trouve plus de migration en attente.
Les secrets, réglages JWT, droits, soldes, promotions et cinq Cron sont inchangés.
La maintenance automatique de 07:15 à Toronto est terminée avec HTTP 200 sans
erreur. Aucun achat n'était à reprendre : les preuves financières historiques
restent absentes tant qu'une relecture fournisseur n'a pas eu lieu. Le client
Flutter n'a pas encore été livré ; aucun APK/AAB, commit/push ou déploiement
Cloudflare n'a été réalisé. Les commandes ci-dessous restent une trace du
parcours de livraison, et ne sont pas à relancer pour ces versions déjà actives.

La correction initiale décrite ci-dessous a été préparée **localement uniquement**,
avant l'autorisation de déploiement mentionnée ci-dessus. La configuration sandbox
existante reste inchangée ; aucun secret, activation commerciale, APK ou AAB
n'a été modifié ou exécuté pendant cette correction et sa livraison serveur.

### Résultat de l'audit

L'achat `super_likes_30` est enregistré en sandbox avec une transaction unique,
une seule allocation de 30 crédits et un solde final de 34. RTDN est traité sans
erreur. La finalisation est terminée dans le registre serveur ; les deux tentatives
n'ont pas doublé les crédits. Une lecture fraîche de Google après consommation
reste à faire : le snapshot initial n'est pas une preuve de cet état final.
Le montant actuel est absent et n'a pas été remplacé par un prix catalogue.

Le VIP n'a pas changé : expiration le 18 décembre 2026 à 10:53:32 à Toronto.
La provenance réelle `temporary_feature_test` est administrative, sans flag de
promotion retourné par le RPC. Ne pas lui attribuer artificiellement l'étiquette
« offre de bienvenue ». Pour un vrai bénéficiaire identifié par le RPC ou une
provenance promotionnelle explicite, l'interface affiche l'offre des 1 000 premiers
comptes, la gratuité et la date réelle disponible. Ne jamais fabriquer une date
de trois mois à partir de la date d'affichage.

### Migration et fonctions à livrer ultérieurement

Nouvelle migration : `202612010001_billing_display_evidence.sql`.
Elle crée une table privée de preuves de lecture Google, un RPC d'écriture réservé
au service et un RPC de consultation réservé aux administrateurs complets actifs.
Elle ne migre ni ne réécrit les droits, les crédits, les promotions ou les dates.
Les migrations historiques restent intactes.

Après revue et autorisation de livraison, contrôler la liste et le dry-run avant
d'appliquer cette migration, puis redéployer ces cinq consommateurs du runtime :

```sh
supabase migration list --linked
supabase db push --linked --dry-run
supabase db push --linked
supabase functions deploy verify-store-purchase --project-ref heqkgexzlhdnmrkuikle
supabase functions deploy google-play-rtdn --project-ref heqkgexzlhdnmrkuikle
supabase functions deploy store-subscription-events --project-ref heqkgexzlhdnmrkuikle
supabase functions deploy google-play-reconcile --project-ref heqkgexzlhdnmrkuikle
supabase functions deploy billing-maintenance --project-ref heqkgexzlhdnmrkuikle
```

Ces commandes n'avaient pas été exécutées lors de la phase de correction locale ;
leur résultat de livraison ultérieure est consigné en tête de cette section.
Préserver les réglages
JWT existants de chaque fonction et l'autorisation serveur sandbox ; ne pas activer
les achats commerciaux. La nouvelle version Flutter devra être livrée séparément.
Le client reste compatible avec l'ancien historique si le nouveau RPC manque,
sans inventer de preuve financière ou d'état Google.

### Contrôle des preuves après livraison

Le complément effectue uniquement des GET fournisseur, après l'attribution durable
et la finalisation déjà existantes : état de consommation/confirmation puis
[orders.get](https://developers.google.com/android-publisher/api-ref/rest/v3/orders/get).
Une commande incohérente avec le jeton, le produit, le plan ou la quantité est
rejetée pour l'affichage financier. Une erreur de lecture ne fait pas échouer le
paiement et ne réattribue pas ses avantages.

Si Google refuse cette lecture (403) ou ne renvoie pas de total vérifiable,
conserver « Montant non vérifié auprès de Google Play » ; contrôler manuellement
les droits de lecture du compte de service existant, sans exposer sa clé.
Une réconciliation ultérieure réutilise le même enrichissement pour les achats
déjà connus. Aucune recopie de prix depuis Flutter ou le catalogue n'est admise.

L'administrateur distingue Sandbox/Production, origine, quantité, commande,
statut, remboursement et états fournisseur. Les achats sandbox et droits gratuits
sont exclus des transactions admissibles au chiffre d'affaires réel. Les totaux
vérifiés sont stockés séparément et ne remplissent pas les anciennes colonnes de
montants sandbox. `revenue_eligible` est un filtre d'admissibilité, pas un calcul de
revenu net après taxes et remboursements partiels.

En recette, vérifier le message produit et le solde courant, l'absence de contrôle
d'annulation sur un droit manuel/promotionnel, puis la conservation de ces
contrôles sur un abonnement payant Google, Stripe ou Apple. Les tests SQL sont
exécutés sur une base locale, avec rollback des données de test ; jamais sur la
production. Résultats : 62 tests Flutter, 83 tests TypeScript, 205 assertions SQL et 11 endpoints
validés par Deno. L'analyse Flutter ne signale aucun problème.

## Sandbox — configuration actuelle limitée

Après la demande d'activation pour trois testeurs de licence, seul
`GOOGLE_PLAY_ALLOW_TEST_PURCHASES=true` a été ajouté. Les achats commerciaux
restent désactivés et la maintenance reste active. Le contrôle Auth a trouvé
un seul compte correspondant, actif, non banni, non supprimé et avec email confirmé.
Deux adresses demandées ne correspondent actuellement à aucun email canonique
ni identité Auth ; elles ne bénéficient donc d'aucun accès effectif.

La configuration serveur existante autorise le compte propriétaire et une
adresse supplémentaire, tous deux inclus dans la demande. L'exclusivité a été
vérifiée par correspondance des empreintes, sans révéler les valeurs secrètes.
Les trois paramètres partagés de téléphonie sont strictement inchangés :
`MAPLOV_TEST_OWNER_USER_ID`, `MAPLOV_TEST_ALLOWED_EMAILS`, `MAPLOV_SHARED_TEST_PHONE`.
La troisième adresse n'est pas dans la liste partagée actuelle ; l'y ajouter
élargirait aussi les autorisations téléphoniques, ce qui n'est pas autorisé.
Son activation reste bloquée dans le périmètre de configuration existant.
Ne pas utiliser un email de contact ou des métadonnées utilisateur comme preuve
d'identité, ni créer ou confirmer automatiquement les deux comptes manquants.

Aucun développement, déploiement, migration ou achat effectué pour cette
configuration. Les fonctions continuent d'imposer les contrôles d'identité,
d'email confirmé, de profil actif et de propriété du reçu déjà implémentés.
Les anciennes mentions de sandbox désactivé ci-dessous décrivent l'état
antérieur à cette activation limitée.

## Maintenance de production — état actuel

Après autorisation explicite, `maplov-billing-maintenance` est installé dans
`heqkgexzlhdnmrkuikle`, identifiant Cron **6**, fréquence `*/5 * * * *`.
Le script existant `supabase/maintenance/install_billing_jobs.sql` a été exécuté
sans modification, avec `maplov.authorize_billing_schedule='yes'`. Les quatre
Cron existants ont conservé leurs identifiants, fréquences, commandes et état actif.
Cron, Vault et le worker `pg_net` 0.20.3 ont été vérifiés avant installation.

Les deux entrées Vault manquantes ont été créées :
`maplov_billing_maintenance_url` et `maplov_billing_service_role`. La clé serveur
déjà utilisée par l'environnement Edge a été transmise en mémoire par HTTPS et
paramètres SQL liés, puis comparée par empreinte sans être affichée ou enregistrée
sur disque. Il s'agit de la clé serveur actuelle, pas de l'ancien JWT `service_role`.
Les autres clés et le secret Vault de suppression de compte n'ont pas été modifiés.

Seul `BILLING_MAINTENANCE_ENABLED=true` a été ajouté aux secrets Edge.
`GOOGLE_PLAY_ALLOW_TEST_PURCHASES` et
`GOOGLE_PLAY_COMMERCIAL_PURCHASES_ENABLED` restent absents, donc faux par défaut.
Le contrôle avant activation comptait zéro abonnement Platinum, zéro lot mensuel,
zéro achat Google connu et zéro notification à reprendre : aucun droit existant
ne devait être crédité ou expiré à la première exécution. La politique reste `expire`.
Les sondes authentifiées ont vérifié le refus 409 avant activation, puis le refus
400 d'une tâche volontairement invalide après activation, sans exécution métier.

Première exécution réelle vérifiée le **28 novembre 2026 à 18 h 15 (Toronto)** :
Cron `succeeded` (run 15096), requête pg_net 2903, HTTP **200**, sans timeout.
Le traitement métier `44dfb912-de36-4bf6-a0c8-ea6a02528bf3` est `completed` :
Google 0 reprise / 0 échec ; remboursements 1 page lue, 0 événement, 0 échec ;
Platinum 0 compte vérifié / 0 lot attribué, conformément au précontrôle.
Le curseur de remboursement et la date de succès ont été enregistrés, sans
page restante ni code d'erreur. Les quatre autres Cron restent inchangés et actifs.
Vault est inaccessible aux rôles `anon` et `authenticated`, et la commande Cron
ne contient aucune clé en clair. Aucun blocage ni intervention manuelle restante
pour cette mise en service. Aucun achat réel, migration, redéploiement de code ou
changement des promotions, de Stripe ou d'Apple n'a été effectué.

Le diagnostic Google configuration/OAuth/catalogue a été confirmé par l'administrateur avec
3 abonnements, 24 base plans et 10 produits ponctuels ; il n'a pas été redéveloppé.
Les sections de préparation ci-dessous conservent leur contexte historique ; cet
état actuel remplace leurs anciennes mentions de maintenance désactivée.

## État après déploiement autorisé

La migration 008 du Jardin Secret est également appliquée : album privé vide à
la création d'un compte et rattrapage des comptes non supprimés sans album. Neuf
albums ont été ajoutés, sans remplacer les albums ou photos existants. Cet album
utilise le quota ordinaire du compte ; aucun quota ou avantage Billing n'est changé.

Les migrations 003 à 007 et les sept fonctions Billing listées dans ce guide
ont été appliquées à `heqkgexzlhdnmrkuikle` le 27 novembre 2026, après contrôle
des données et sauvegarde du schéma et des fonctions remplacées. 001 et 002
étaient déjà appliquées. 007 corrige les demandes Jardin Secret avant autorisation
sans donner accès aux photos. Les commandes de préparation ci-dessous servent
désormais de procédure de référence, pas de liste de travaux encore en attente.

Les deux interrupteurs d'achat restent désactivés ; la maintenance a été activée
ultérieurement comme décrit ci-dessus. Aucun achat, commit/push ou publication
Play. Les contrôles SQL distants
confirment les permissions protégées et le seuil VIP inchangé à 1 000.

Prochaines étapes : publication du client par le commit Cloudflare de
l'utilisateur, puis configuration et recette sandbox après autorisation explicite.
Le diagnostic configuration/OAuth/catalogue a depuis été confirmé par l'administrateur.
La vérification JWT de passerelle de `verify-store-purchase` est restée activée ;
ne pas la désactiver pour rejouer un exemple historique de commande.

## Derniers ajustements — projet existant et contrôles avant déploiement

La recette cible uniquement `heqkgexzlhdnmrkuikle`. Aucun deuxième projet cloud
n'est nécessaire. Les copies PostgreSQL Docker utilisées pour la validation sont
locales et ne sont pas des environnements cloud supplémentaires.

### Comptes sandbox autorisés

`GOOGLE_PLAY_ALLOW_TEST_PURCHASES` reste faux par défaut. Après autorisation de
recette, le serveur exige également un UUID égal à `MAPLOV_TEST_OWNER_USER_ID`
ou un email présent dans `MAPLOV_TEST_ALLOWED_EMAILS` (liste séparée par virgules,
comparaison normalisée), un email Auth confirmé, un profil actif et un compte
ni supprimé ni banni. Même le propriétaire UUID doit avoir un email confirmé.
Les règles existantes des comptes de test téléphoniques ne sont pas modifiées.

Les contrôles s'appliquent au propriétaire serveur du reçu, y compris en
restauration, RTDN, remboursement et réconciliation. Une attestation SQL privée
liée à l'email canonique expire après deux minutes ; le worker la rafraîchit avant
les nouvelles allocations mensuelles. Retirer un compte de la liste empêche les
nouvelles attributions après vérification serveur ; cela ne supprime pas ses
droits acquis. Le parcours de réduction traite encore les remboursements et
révocations des reçus déjà liés, même avec le drapeau sandbox désactivé, sans
nouveaux crédits, prolongation ou réactivation. Les transactions indépendantes
restent protégées. Une attestation ne doit jamais être saisie par Flutter.

`GOOGLE_PLAY_COMMERCIAL_PURCHASES_ENABLED` reste absent ou faux. Les nouveaux
achats commerciaux sont alors refusés côté serveur ; les anciens achats déjà
liés restent réconciliables. Aucun changement de configuration Flutter ne
contourne ces deux contrôles. Ne modifier aucun de ces secrets pendant la
préparation locale. La maintenance et le Cron restent également désactivés.

### Diagnostic administrateur en lecture seule

L'endpoint `google-play-diagnostics` et le bouton **Diagnostic Google Play** dans
Paiements vérifient une session Supabase, le rôle complet `admin`, le profil actif
et l'email confirmé avant tout appel Google. Aucun secret supplémentaire n'est
nécessaire. Après autorisation, cette fonction peut être déployée seule avant
les migrations : elle ne dépend pas des nouveaux RPC.

```sh
# Étape ultérieure, après autorisation explicite :
supabase functions deploy google-play-diagnostics --no-verify-jwt
```

Ouvrir ensuite Paiements avec le compte administrateur autorisé. Le diagnostic
vérifie l'identité du compte `maplov-billing@maplov.iam.gserviceaccount.com`,
le package, la structure de la clé, un OAuth neuf et treize GET du catalogue.
Il attend trois abonnements, leurs huit plans chacun et dix extras avec leur
option officielle. Les statuts HTTP distinguent notamment 401, 403 et 404.
`catalogReadable` confirme les lectures ; `catalogComplete` confirme les éléments
attendus ; les indicateurs par produit exposent aussi la compatibilité et le
nombre d'options. Aucun jeton, clé privée ou corps d'erreur Google n'est retourné.

L'échange OAuth utilise un POST d'authentification, sans mutation du catalogue.
Les seules opérations Publisher du diagnostic sont des GET. Les lectures
réussies prouvent les permissions de catalogue, pas toutes les permissions de
vérification/remboursement d'un achat : ces dernières restent à confirmer lors
de la recette de reçus sandbox autorisés. Voir la
[référence officielle des options ponctuelles](https://developers.google.com/android-publisher/api-ref/rest/v3/monetization.onetimeproducts).
Aucun appel OAuth ou Publisher réel n'a été exécuté pour ces ajustements locaux.

### Précontrôle SQL et ordre de déploiement

Exécuter pour revue le fichier `supabase/maintenance/billing_preflight_readonly.sql`
avec le SQL Editor ou la commande CLI indiquée plus bas. Il ouvre une transaction
READ ONLY et termine par ROLLBACK. Les sorties sont agrégées, sans jetons ni emails.
Il a été validé sur la base locale avant migrations, pas sur les données distantes.

Examiner les signatures manquantes et les contraintes non validées, prestataires
inattendus, périodes invalides et références orphelines. Les ancrages de définition
ne s'appliquent pas tous à chaque fonction : comparer chaque fonction à la
migration qui l'adapte, sans exiger que toutes les colonnes booléennes soient vraies.
Vérifier aussi les ACL/RLS et l'historique des anciens reçus Google sans environnement.
Ces reçus non classifiés ne peuvent recevoir de nouvelles allocations mensuelles
tant que le parcours Google vérifié n'a pas confirmé leur environnement ; leurs
droits déjà acquis restent préservés. Prévoir leur restauration/réconciliation
avant de démarrer le worker d'allocations.
Un doute nécessite une analyse des données, pas une correction automatique.

La comparaison des résolveurs montre les transitions de **droits de base**, sans
modifier ou recalculer la promotion VIP. Le nouveau résolveur peut rétablir un
droit valide non courant et écarter un abonnement futur. Revoir chaque transition
agrégée avant application et examiner ses sources avec un administrateur si besoin.
Le seuil des 1 000 premiers comptes valides et les trois mois VIP restent inchangés.

001/002 sont déjà appliquées. Le dernier dry-run connu attendait 003/004/005 ;
006 est la seule nouvelle migration de cette correction. Le prochain dry-run doit
présenter ces quatre migrations dans cet ordre. Conserver une sauvegarde des
définitions et des fonctions actuelles avant toute application autorisée.
006 déplace le cœur d'attribution dans le schéma privé et change la signature du
wrapper ; les anciens endpoints doivent donc être remplacés après le schéma et
avant toute activation sandbox. Ils échoueront de manière fermée dans l'intervalle.
Déployer toutes les fonctions listées ci-dessous, puis vérifier un compte autorisé
et un compte exclu avant d'envisager l'activation manuelle des tests. La maintenance
et la planification demandent une autorisation distincte ; elles ne font pas partie
des commandes de déploiement de fonctions.

### Validation locale et arrêt de la recette

238 tests Flutter, 75 tests TypeScript, 219 assertions SQL et onze endpoints
vérifiés par Deno. Analyse Flutter sans problème ; golden Profil conservé.
Les tests concurrents de reçus, allocations et activations passent. Aucun AAB
recompilé. Les comptes et reçus de ces tests sont fictifs, dans Docker uniquement.

Pour interrompre une recette ultérieure, désactiver les nouveaux achats côté
Flutter et le drapeau serveur sandbox ; conserver le verrou commercial désactivé.
Garder le wrapper sécurisé 006 et les registres pour traiter les remboursements
et révocations. Ne pas rétablir un ancien endpoint sans restriction, supprimer
des crédits ou retirer les journaux pour effectuer un rollback.

## Architecture et configuration

Flutter sélectionne un produit, un base plan et son Offer Token depuis Play.
`verify-store-purchase` authentifie le compte Supabase et interroge Google.
`apply_google_play_purchase` attribue les droits et enregistre la finalisation
dans une même transaction. Le serveur confirme/consomme seulement après ce commit.
Flutter ne confirme ni ne consomme les achats Google lui-même.

`google-play-rtdn` conserve les restrictions JWT de la version déployée récupérée
en lecture seule. `store-subscription-events` reste compatible avec Apple et
mutualise son éventuel traitement Google. Les deux routes utilisent le même
registre privé et les mêmes contraintes d'unicité.

Les valeurs suivantes sont des identifiants publics, pas des secrets :

| Configuration | Valeur attendue |
| --- | --- |
| Projet Google / numéro | `maplov` / `942983186748` |
| Package | `ca.maplov.app` |
| Compte de facturation | `maplov-billing@maplov.iam.gserviceaccount.com` |
| Identité Push | `maplov-rtdn-push@maplov.iam.gserviceaccount.com` |
| Topic | `projects/maplov/topics/maplov-billing-rtdn` |
| Subscription | `projects/maplov/subscriptions/maplov-billing-rtdn-push` |
| Audience RTDN | `https://heqkgexzlhdnmrkuikle.supabase.co/functions/v1/google-play-rtdn` |

Ne pas recréer ces ressources ni modifier leurs IAM. La route principale impose
les valeurs connues. Les anciens secrets `GOOGLE_PUBSUB_AUDIENCE` et
`GOOGLE_PUBSUB_SERVICE_ACCOUNT` concernent la compatibilité de la route historique.
Ils ne permettent pas de substituer l'audience de la route RTDN validée.

| Secret / configuration serveur | Utilisation |
| --- | --- |
| `GOOGLE_PLAY_SERVICE_ACCOUNT_JSON` | JSON de compte de service, signature OAuth RS256 côté serveur uniquement |
| `GOOGLE_PLAY_PACKAGE_NAME` | `ca.maplov.app`, toute autre valeur est refusée par le helper historique |
| `SUPABASE_URL` | Projet Supabase cible, injecté par l'environnement Edge |
| `SUPABASE_ANON_KEY` | Clé publique injectée côté Edge pour valider la session utilisateur ; ne remplace jamais le Bearer utilisateur |
| `SUPABASE_SERVICE_ROLE_KEY` | Client serveur et authentification du job de reprise ; jamais dans Flutter |
| `GOOGLE_PLAY_ALLOW_TEST_PURCHASES` | `false` par défaut ; autorisation globale sandbox, insuffisante sans compte autorisé |
| `GOOGLE_PLAY_COMMERCIAL_PURCHASES_ENABLED` | `false` par défaut ; contrôle serveur des nouveaux achats commerciaux |
| `MAPLOV_TEST_OWNER_USER_ID`, `MAPLOV_TEST_ALLOWED_EMAILS` | UUID propriétaire ou emails explicitement autorisés ; email confirmé et compte actif obligatoires pour Billing |
| `GOOGLE_PUBSUB_AUDIENCE`, `GOOGLE_PUBSUB_SERVICE_ACCOUNT` | Ancienne route Google uniquement |

Les deux secrets Google Play sont configurés dans le projet existant selon la
confirmation de l'administrateur. Leur validité OAuth et leurs permissions
restent à vérifier avec le diagnostic serveur décrit ci-dessous. Ne jamais les
placer dans Git, un fichier public, une ligne de commande conservée dans
l'historique ou le chat. Ne pas créer de clé
pour le compte Push : son JWT est fourni par Pub/Sub et vérifié avec les clés
publiques Google.

Une fédération d'identité avec échange STS/impersonation évite une clé longue
durée et serait préférable si un émetteur compatible avec l'hébergement Edge est
disponible. Cet adaptateur n'est pas implémenté : ne pas déclarer la fédération
opérationnelle et ne pas activer de nouveaux droits IAM automatiquement.

Les achats de test portent `environment=sandbox` dans le registre. Le serveur
les refuse par défaut. La recette utilisera le projet existant
`heqkgexzlhdnmrkuikle`, conformément à la décision de l'administrateur. La
migration 006 et toutes les fonctions protégées doivent être installées avant
toute activation sandbox. Seuls les comptes explicitement autorisés côté
serveur peuvent acquérir des droits de test dans cette base.

## Préparation d'un déploiement ultérieur

Ces commandes sont fournies pour revue, elles n'ont pas été exécutées en
production. Vérifier le projet lié et l'historique distant, puis obtenir
l'autorisation de déployer. Le projet RTDN attendu est `heqkgexzlhdnmrkuikle`.
Ne pas substituer une référence d'un autre environnement issue d'anciens fichiers.
Le CLI lit aussi les références `env(...)` de `supabase/config.toml` : si
`SEND_EMAIL_HOOK_URI` ou `SEND_EMAIL_HOOK_SECRET` manque localement, le chargement
peut échouer avant toute connexion. Charger la configuration locale existante par
le canal sécurisé habituel, sans afficher ses valeurs ni modifier les secrets
distants. Ce contrôle de configuration locale ne valide pas OAuth Google.

```sh
supabase migration list --linked
supabase db query --linked --file supabase/maintenance/billing_preflight_readonly.sql
supabase db push --linked --dry-run
```

Les migrations `202611270001` / `202611270002` sont déjà appliquées selon
l'historique vérifié précédemment. Les migrations en attente étaient 003, 004
et 005 ; cette correction ajoute uniquement
`202611270006_google_play_test_access.sql`. Le prochain dry-run doit donc
présenter 003, 004, 005 et 006. Vérifier leur présence et
l'ordre dans la sortie dry-run avant tout push ; ne pas marquer une migration
appliquée sans vérifier le schéma correspondant. Sauvegarder les définitions,
permissions et politiques touchées, ainsi que les fonctions Edge déployées.

Après revue du précontrôle, validation du diagnostic et autorisation explicite :

```sh
supabase db push --linked
supabase functions deploy verify-store-purchase
supabase functions deploy google-play-rtdn --no-verify-jwt
supabase functions deploy store-subscription-events --no-verify-jwt
supabase functions deploy google-play-reconcile --no-verify-jwt
supabase functions deploy billing-maintenance --no-verify-jwt
supabase functions deploy google-play-test-access --no-verify-jwt
supabase functions deploy google-play-diagnostics --no-verify-jwt
```

`--no-verify-jwt` désactive la vérification de passerelle Supabase, pas celle du
code : vérification utilisateur Supabase pour les achats, OIDC Google pour RTDN,
Apple JWS pour Apple, Bearer serveur exact pour le job. Ne pas désactiver ces
contrôles applicatifs. Déployer les fonctions historiques inchangées Stripe
n'est pas requis par cette livraison.

Configurer ensuite, manuellement, un appel serveur périodique POST à
`/functions/v1/google-play-reconcile`, avec le secret serveur dans un en-tête
protégé. Ne pas mettre ce secret dans une URL ou les logs. Fréquence conseillée
de recette : une minute ; dimensionner selon la charge réelle avant production.
Le moteur existant traite au plus 25 notifications et 25 achats par appel ; il reprend les
échecs de finalisation avec backoff et relit aussi les achats enregistrés depuis
plus de six heures. Superviser les compteurs et le retard de la file. Aucune
planification automatique n'a été créée. Pour la nouvelle installation, utiliser
le job unifié décrit dans la section Mission 2 afin d'éviter deux ordonnanceurs
rejouant inutilement la même file.

L'application reste verrouillée par défaut. Un build de recette autorisé pourra
utiliser :

```sh
flutter run --dart-define-from-file=config/google_play_test.dart-define.json
```

Ce drapeau n'active pas de produits dans Play Console et ne remplace pas la
configuration serveur. Le build local de validation utilise la valeur par défaut
`false`. Ne pas exécuter simultanément `flutter test` et un build Android : les
deux régénèrent les registrants de plugins Flutter.

Signature locale : la copie
`build/app/outputs/bundle/release/maplov-google-billing-local-signed-20261127.aab`
a été signée et vérifiée avec la clé d'upload existante après demande explicite.
Les nouveaux achats restent désactivés dans cet artefact et il n'a pas été publié.
Pour les prochains builds, suivre la [checklist de signature Android](play_store/release_checklist.md#release-command)
et définir `MAPLOV_REQUIRE_RELEASE_SIGNING=true` avec le mot de passe provenant
du Trousseau ; ne pas l'enregistrer dans les propriétés du projet ou Git.

## Recette Google Play Console

Utiliser une piste interne et des testeurs de licence, sans paiement réel.
Installer depuis Play avec le package et la signature attendus. Les 24 base plans
et les dix options doivent être accessibles aux testeurs dans leur pays. Ne pas
activer la commercialisation publique pour effectuer cette recette.
Pour les extras, vérifier aussi l'option unique compatible avec l'API native du
plugin installé : son `offerToken` concerne les abonnements. Une configuration
ponctuelle exigeant un Offer Token spécifique ou plusieurs options demande une
évolution de l'adaptateur ; ne pas supposer qu'elle est achetable avant la recette.

1. Vérifier prix, devise, période, renouvellement/prépayé et Offer Token du plan
   choisi ; tester au moins deux pays/devises. Aucun prix Android ne vient de CAD/XAF
   dans le catalogue préparatoire.
2. Acheter Plus mensuel, VIP trimestriel, Platinum annuel et chaque prépayé ;
   comparer expiration et base plan au snapshot Google vérifié côté serveur.
3. Tester paiement lent, refus, annulation, grâce, suspension, pause, reprise,
   résiliation jusqu'à expiration, renouvellement et recharge prépayée.
4. Acheter chacun des dix extras, plusieurs fois, puis restaurer/redémarrer.
   Une transaction crédite une fois ; une nouvelle transaction crédite à nouveau.
5. Couper le réseau après attribution, avant confirmation/consommation ; vérifier
   que le job reprend et que les droits ne sont pas doublés. Surveiller les délais
   de confirmation Google, particulièrement les prépayés courts.
6. Tester changement Plus→VIP→Platinum et retour, solde de période Google,
   remplacement lié, puis arrivée tardive de l'ancien jeton. Un abonnement payé
   actif sur un autre prestataire bloque le lancement d'un second abonnement Android.
7. Rejouer RTDN sur les deux routes ; invalider JWT, audience, email, package et
   subscription. Tester vrais RTDN achat/annulation/voided, refus API et reprise.
8. Tester remboursement total/partiel, Super Likes partiellement dépensés et
   Boosts/Pass cumulés avec achats Stripe indépendants.
9. Vérifier comptes distincts, restauration après réinstallation et reçus legacy.
   Un reçu historique sans association vérifiable demande une revue serveur ; ne
   pas le réattribuer sur simple possession du jeton.
10. Vérifier les privilèges, badges, filtres, confidentialité et ordre Discovery,
    puis les régressions Apple/Stripe et les promotions existantes.

Ne pas copier de jetons d'achat dans les comptes rendus. Les tables privées
contiennent les reçus nécessaires à la reprise et sont réservées au serveur.
Leurs sauvegardes doivent bénéficier de la même protection que les secrets.

## Reprise et rollback sans perte de droits

1. Désactiver les nouveaux achats dans le prochain client (`GOOGLE_PLAY_PURCHASES_ENABLED=false`)
   et stopper une éventuelle publication. Préserver restauration et traitement
   des achats déjà engagés. Le drapeau client ne bloque pas les anciens clients.
2. Conserver les registres, identités, allocations et notifications privées ainsi
   que les droits déjà attribués. Ne supprimer ni table, ni achat, ni ligne de
   migration appliquée, ni valeur d'enum `platinum`.
3. En cas de défaut d'interface, revenir à un client compatible conservant les
   règles de vérification durable. En cas de défaut serveur, corriger par migration
   additive et conserver l'ordre commit→confirmation/consommation.
4. Le retour à l'ancien backend qui confirmait avant d'attribuer les droits est
   dangereux. Ne pas le réinstaller pour traiter des achats en attente. Garder un
   worker compatible avec le nouveau registre jusqu'au drainage de la file.
5. Pour annuler seulement le classement Discovery, utiliser une migration revue
   restaurant la définition sauvegardée du moteur et invalider les anciens
   curseurs. Conserver le résolveur des sources indépendantes et Platinum :
   l'ancien résolveur basé uniquement sur `is_current` masquerait les nouveaux droits.
6. Les secrets, topics, abonnements Pub/Sub et données utilisateurs ne sont pas
   modifiés par cette procédure. Toute opération de production exige une nouvelle
   autorisation et un contrôle des droits encore actifs.

## Références techniques

- [Cycle des achats ponctuels et ordre de finalisation](https://developer.android.com/google/play/billing/lifecycle/one-time)
- [API achats ponctuels v2](https://developers.google.com/android-publisher/api-ref/rest/v3/purchases.productsv2)
- [API abonnements v2](https://developers.google.com/android-publisher/api-ref/rest/v3/purchases.subscriptionsv2)
- [Codes RTDN officiels](https://developer.android.com/google/play/billing/rtdn-reference)
- [Abonnements et changements de forfait](https://developer.android.com/google/play/billing/subscriptions)
- [Package Android installé](https://pub.dev/packages/in_app_purchase_android/versions/0.5.5)
- [Voided Purchases : filtres, pagination et quantités partielles](https://developers.google.com/android-publisher/api-ref/rest/v3/purchases.voidedpurchases/list)
- [Options ponctuelles et compatibilité legacy](https://developer.android.com/google/play/billing/one-time-product-multi-purchase-options-offers)
- [Ordonnancement Edge Functions avec Vault](https://supabase.com/docs/guides/functions/schedule-functions)

## Mission 2 — activation manuelle ultérieure

La promotion validée reste **trois mois Premium VIP pour les 1 000 premiers
comptes valides**. Aucun seuil ni code de promotion n'est modifié. La seule
migration nouvelle de Mission 2 est `202611270005_billing_maintenance.sql`.
Elle n'installe aucun Cron et n'active aucun achat.

### Allocation mensuelle Platinum

Le worker `allocate_platinum_monthly_benefits` attribue quatre crédits de Boost
de 30 minutes et trente Super Likes par cycle mensuel. Il réutilise le solde de
Super Likes et les entitlements de visibilité existants. Le membre active son
Boost dans « Mon abonnement et mes achats » ; un UUID rend un retry d'activation
idempotent. Un Boost acheté et un Boost inclus utilisent le même verrou de cumul.

Les cycles sont ancrés en mois calendaires UTC, indépendamment du paiement
mensuel/trimestriel/semestriel/annuel ou prépayé. Les abonnements déjà présents
commencent au plus tôt à la date d'effet de la fonctionnalité. Une nouvelle
charge, une extension ou deux droits Platinum simultanés ne doublent pas le lot.
Une résiliation sans expiration conserve les attributions prévues jusqu'à
l'échéance effective. Aucun nouveau lot n'est attribué après cette échéance.

La politique se règle dans **Administration → Paiements → Supervision Billing** :

| Politique | Unités inutilisées |
| --- | --- |
| `expire`, défaut | Expiration à la fin du cycle ou du droit Platinum ; seuls les crédits inclus restants sont retirés |
| `carry` | Conservation et cumul des unités acquises, y compris après la fin du droit, sans nouveaux lots après expiration |

Un changement s'applique uniquement aux prochaines allocations. Les lots déjà
attribués conservent leur politique. Les achats indépendants et les Boosts déjà
activés sont préservés. Les unités incluses sont dépensées avant les crédits
Google payants pour permettre des remboursements ciblés.

### Remboursements et supervision

Le scanner demande les achats ponctuels **et** abonnements, avec quantités
partiellement remboursées, dans la fenêtre maximale de 30 jours de Google. Les
fenêtres se chevauchent de 24 heures ; la page, ses événements et le curseur
sont enregistrés atomiquement. Un bail empêche deux scanners simultanés.
Un curseur rejeté par Google redémarre la fenêtre et la déduplication protège
les événements déjà enregistrés. La quantité actuelle vérifiée via `productsv2`
fait autorité : les quantités de pages qui se chevauchent ne sont pas additionnées.
Un ancien remboursement d'abonnement ne supprime pas une période courante valide.

Le scanner est borné à deux pages de 25 événements par invocation. Le traitement
relit au plus 25 événements enregistrés, avec backoff et revue après échecs répétés.
Les tâches utilisent un budget souple de 35 secondes par composant ; une requête
déjà commencée peut dépasser ce budget, mais les travaux non commencés restent
dans les files. Une interruption ne déplace jamais un curseur avant persistance.

Un remboursement découvert sans achat local peut être identifié auprès de Google.
L'association vérifiée à un utilisateur reste obligatoire. Les cas inconnus ou
non vérifiables sont conservés pour revue serveur. Aucun utilisateur n'est choisi
sur la simple possession d'un reçu. Les achats actifs jamais synchronisés et
non remboursés restent couverts par la restauration native.

L'écran **Paiements** existant montre les 100 dernières erreurs, notifications à
traiter, remboursements et allocations, ainsi que les 50 dernières tâches.
L'accès exige un administrateur complet actif ; un modérateur ou un membre ne
peut pas lire ces données par le RPC. Les sorties ne contiennent ni reçus bruts,
ni JWT, ni secrets, ni corps RTDN, ni jetons de pagination. Les erreurs de
relecture des achats et les finalisations en échec sont visibles séparément.
Vérifier régulièrement la date du dernier balayage : après plus de 30 jours
d'arrêt, l'API Google ne permet plus un rattrapage complet de la période perdue.

### Tâche serveur sécurisée, non activée

`billing-maintenance` réutilise le moteur de `google-play-reconcile` directement,
sans requête HTTP interne. Il lance les retries, le balayage et les allocations.
Il exige un Bearer égal à la clé serveur Supabase et le drapeau serveur
`BILLING_MAINTENANCE_ENABLED=true`. Sans ce drapeau, il répond 409 sans traitement.
Une requête sans authentification correcte répond 401 avant tout accès aux données.

Les corps acceptés sont `{"task":"all"}`, `{"task":"google"}`,
`{"task":"refunds"}` et `{"task":"platinum"}`. Les réponses et l'historique
contiennent des compteurs sans secrets. Un composant défaillant n'empêche pas
les autres de s'exécuter ; l'exécution est marquée en échec et renvoie 503.

Le modèle `supabase/maintenance/install_billing_jobs.sql` utilise Cron, pg_net et
Vault. C'est un fichier **manuel hors migrations**. Sans
`maplov.authorize_billing_schedule='yes'`, il échoue avant de créer une tâche.
Ce refus a été testé localement. Il ne faut pas ajouter ce modèle aux migrations.

Après autorisation explicite, dans le projet existant `heqkgexzlhdnmrkuikle` :

1. Vérifier la disponibilité de Cron, pg_net et Vault, puis appliquer la migration
   005 puis 006 après leurs prérequis, en suivant le dry-run des migrations.
2. Déployer `billing-maintenance` et configurer ses secrets par canal sécurisé.
   La configuration doit inclure les identifiants Google existants et, uniquement
   pour la recette, `GOOGLE_PLAY_ALLOW_TEST_PURCHASES=true`.
3. Activer `BILLING_MAINTENANCE_ENABLED=true` seulement après validation des
   comptes autorisés et accord pour les tâches serveur. Rien n'est
   activé automatiquement par le code ou par l'application Flutter.
4. Configurer dans Vault `maplov_billing_maintenance_url` avec l'URL du projet
   existant terminée par `/functions/v1/billing-maintenance`, et
   `maplov_billing_service_role` avec son Bearer serveur. Ne jamais recopier ces
   valeurs dans Flutter, le SQL du Cron, les logs, Git ou le chat.
5. Après revue du modèle et confirmation du projet, définir explicitement le
   paramètre de session d'autorisation et exécuter le modèle. Il programme un
   seul job nommé `maplov-billing-maintenance`, toutes les cinq minutes.
6. Vérifier les premières exécutions dans Paiements et adapter la fréquence au
   volume réel. Ne pas installer simultanément un Cron de retries identique sur
   l'ancienne route ; les deux partagent le même registre mais cela gaspillerait
   le quota API.

Commandes de préparation fournies, non exécutées à distance :

```sh
supabase db push --linked --dry-run
# Après autorisation et contrôle du projet existant :
supabase db push --linked
supabase functions deploy billing-maintenance --no-verify-jwt
```

La migration doit précéder la fonction : le suivi des erreurs et les nouveaux
workers appellent les nouveaux RPC. Aucun secret, scheduler ou déploiement de
production n'a été modifié pendant Mission 2.

### Configuration Flutter de recette

Le fichier versionnable `config/google_play_test.dart-define.example.json`
active `BILLING_TEST_MODE` et les achats uniquement dans cette configuration.
Il contient la référence et l'URL publiques du projet existant, avec un placeholder
pour la clé publique. En faire une copie locale ignorée, par exemple
`config/google_play_test.dart-define.json`, puis renseigner la **clé publique**
de ce même projet Supabase. Ne jamais fournir une clé
serveur ou une clé Google à Flutter.

Au démarrage, le mode test accepte désormais le projet existant ; il refuse
toujours une référence incohérente et une clé publique non explicitement fournie.
Avant tout nouvel achat Google, Flutter consulte `google-play-test-access` avec
la session courante. Cette vérification améliore le parcours ; la restriction
effective reste imposée à l'attribution côté serveur, même avec un client modifié.
Pour une
stack locale distincte, utiliser `BILLING_TEST_PROJECT_REF=local` et
`http://10.0.2.2:54321` sur émulateur Android, avec sa clé publique locale.
Ne pas pointer cette configuration vers une stack locale contenant des données
réelles : la copie SQL de validation n'est pas automatiquement reliée à une API.

Commande de recette ultérieure, non exécutée pendant cette mission :

```sh
flutter run --dart-define-from-file=config/google_play_test.dart-define.json
```

Une installation provenant de Play sur piste interne reste nécessaire pour la
recette réelle des paiements. La commande ci-dessus prépare le démarrage et
la configuration, sans remplacer la licence testeur, la signature ni les droits du
compte Google. La version commerciale garde les achats désactivés par défaut.
Aucun nouvel AAB n'a été compilé ; l'AAB signé de Mission 1 ne contient donc pas
les changements Mission 2.

### Compatibilité des dix achats ponctuels

Le plugin Android installé reste **0.5.5**, sans changement de dépendance. Son
wrapper expose les prix ponctuels, mais ni `purchaseOptionId` ni Offer Token
ponctuel. Le parcours installé convient aux produits à option d'achat unique
compatible avec l'ancien flux. Le test ajouté vérifie ce cas et le rejet de
plusieurs offres ambiguës. Les 24 plans d'abonnement gardent leur sélection par
Offer Token déjà validée.

Pour chacun des dix produits, vérifier manuellement dans Play Console que
l'option officielle est l'unique option d'achat proposée et qu'elle est marquée
compatible (`legacyCompatible`), sans offres alternatives renvoyées au plugin.
Ne pas changer automatiquement une configuration
commerciale. Le backend continue à vérifier l'identifiant d'option exact avant
d'attribuer les droits. Sans accès API de facturation ni achat de test réel, la
compatibilité effective de la configuration Console reste une étape manuelle.

### Rollback Mission 2 sans perte de données

Avant toute opération distante : autorisation, revue et sauvegarde habituelles.
Pour arrêter la nouvelle automatisation, désactiver `BILLING_MAINTENANCE_ENABLED`
et retirer le seul job Cron nommé `maplov-billing-maintenance` après autorisation.
Ne pas supprimer les lots, allocations, curseurs, crédits ou événements déjà
traités. Maintenir la reprise des achats en cours via le moteur existant.
Les droits achetés restent dans leurs tables d'origine. Les sources mensuelles
ont une provenance explicite : ne jamais soustraire arbitrairement un solde total
ni supprimer un Boost payé pour annuler une attribution incluse.

Ne pas retirer `platinum_allocation_id` ou rétablir `purchase_id NOT NULL` tant
que des Boosts inclus existent. Une annulation de schéma exige une migration
compensatoire revue ; aucun rollback destructif n'est fourni ou exécuté.

### Résultats locaux Mission 2

237 tests Flutter, dont le golden Profil contrôlé visuellement ; 62 tests
TypeScript ; 186 assertions SQL ; neuf endpoints vérifiés par Deno ; analyse
Flutter sans problème. Les tests concurrents portent sur 16 allocations
simultanées et 12 activations identiques, puis sur la limite des crédits et le
cumul avec un achat indépendant. Le refus d'installation automatique du Cron a
été vérifié. Aucun appel Google réel, secret modifié ou paiement réel.
