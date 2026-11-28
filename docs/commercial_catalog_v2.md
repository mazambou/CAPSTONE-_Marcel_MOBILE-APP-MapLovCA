# Catalogue commercial v2 — Plus, VIP et Platinum

Source : grille tarifaire et tableau commercial fournis par Marcel le
27 novembre 2026. L'orthographe des identifiants techniques est `platinum`.

## Livraison et périmètre

Mise à jour : le [premier contact Platinum](platinum_first_contact.md) est
maintenant implémenté dans le code, avec migrations et tests dédiés. Les
paragraphes sur le catalogue et Stripe ci-dessous restent applicables. Le
[raccordement Google Play local](google_play_billing_setup.md) prend désormais en
charge les 34 offres ; son activation reste désactivée par défaut. Les avantages
Platinum sans implémentation explicitement indiquée restent des cibles commerciales.

Le catalogue préparatoire est dans `lib/config/commercial_catalog.dart`.
Il contient les 24 forfaits et les 10 achats ponctuels fournis, les identifiants
Play exacts, les options d'achat, les prix cibles CAD/XAF et les quotas Jardin
secret. Il est utilisable sans Flutter par l'outil de prévisualisation.

Cette version n'est pas raccordée au checkout Stripe existant. Aucun
abonnement actuel n'est renommé, converti ou résilié. Aucune migration, aucun
déploiement, aucune synchronisation Stripe et aucune modification de Play
Console ne sont effectués par cet outil. Les avantages ci-dessous sont la
cible commerciale ; ils ne constituent pas une affirmation de disponibilité.

```bash
dart run tool/preview_commercial_catalog.dart
dart run tool/preview_commercial_catalog.dart --stripe-drafts
```

La seconde commande décrit 68 brouillons de prix : 34 offres × 2 devises.
Les objets sont des spécifications hors ligne, pas des requêtes exécutables
telles quelles : la future synchronisation devra associer un `prod_...`,
vérifier le compte marchand et finaliser le traitement des taxes.

## Identifiants et prix

| Niveau | Produit Play | 1 mois CAD / XAF | 3 mois CAD / XAF | 6 mois CAD / XAF | 12 mois CAD / XAF |
| --- | --- | --- | --- | --- | --- |
| Plus | `maplov_premium_plus` | 12,99 / 5 000 | 34,99 / 13 500 | 59,99 / 23 000 | 99,99 / 30 000 |
| VIP | `maplov_premium_vip` | 19,99 / 8 000 | 54,99 / 19 900 | 89,99 / 30 000 | 149,99 / 40 000 |
| Platinum | `maplov_platinum` | 29,99 / 10 000 | 79,99 / 25 000 | 139,99 / 35 000 | 229,99 / 45 000 |

Chaque produit a quatre forfaits automatiques (`monthly`, `quarterly`,
`semiannual`, `yearly`) et quatre prépayés (`prepaid-1m`, `prepaid-3m`,
`prepaid-6m`, `prepaid-12m`), préfixés du niveau : par exemple
`platinum-quarterly`. Les prix sont identiques pour les deux modes.

Les 10 produits ponctuels utilisent les identifiants sans préfixe `maplov_`
de la grille Play, notamment `boost_30min`. Le catalogue conserve séparément
les anciens identifiants Web comme `maplov_boost_30m` pour préparer leur
compatibilité. Cette correspondance ne modifie pas les droits déjà achetés.

Les anciens abonnements `maplov_plus_monthly`, `maplov_elite_monthly` et
`maplov_vip_monthly` doivent rester vérifiables et restaurables. Leur remplacement
nécessite une transition explicite, sans deuxième facturation automatique.

Les montants du catalogue sont des **prix cibles finaux de référence**, pas les
montants intermédiaires « à saisir » proposés pour Play dans la pièce jointe.
Flutter doit afficher les prix localisés et les offres éligibles effectivement
renvoyés par la boutique. Un produit d'abonnement seul ne permet pas de choisir
un forfait : `findPlayOffer` exige le produit ET son `basePlanId`.

## Droits commerciaux cibles

| Fonctionnalités | Free | Plus | VIP | Platinum |
| --- | --- | --- | --- | --- |
| Proximité, filtres standards, profils aimés, compatibilité | Oui | Oui | Oui | Oui |
| Likes, matchs, messagerie classique et pièces jointes | Oui | Oui | Oui | Oui |
| Réactions, réponses, amis et communauté | Oui | Oui | Oui | Oui |
| Suppression pour tous avant lecture | Oui | Oui | Oui | Oui |
| Voir les likes reçus et visiteurs, confirmations de lecture | — | Oui | Oui | Oui |
| Filtres avancés, silhouette, physique, profession, revenus, origine | — | Oui | Oui | Oui |
| Recherche nationale, retours illimités, filtre membres payants | — | Oui | Oui | Oui |
| Recherche internationale par pays, destinations et voyages | — | — | Oui | Oui |
| Filtre VIP, accès anticipé aux nouveaux profils | — | — | Oui | Oui |
| Suppression après lecture et effacement des deux côtés | — | — | Oui | Oui |
| Modes sous-marin/invisible, découvrabilité et statistiques avancées | — | — | Oui | Oui |
| Contact depuis photo/profil et sans match | Boost actif | Boost actif | Boost actif | Inclus |
| Premier message et popup prioritaires, suivi du premier contact | — | — | — | Inclus |
| Recherche mondiale simultanée et filtre Platinum | — | — | — | Inclus |
| Priorité Discovery | 4e | 3e | 2e | 1re |
| Priorité Likes | Standard | Prioritaire | Prioritaire | Maximale |
| Badge | — | — | VIP | Platinum |
| Boosts de 30 minutes par mois | 0 | 0 | 0 | 4 |
| Super Likes par mois | 0 | 0 | 0 | 30 |
| Albums / photos Jardin secret | 1 / 10 | 3 / 30 | 10 / 100 | 20 / 200 |
| Demandes Jardin secret par jour | Standard, non chiffré | 20 | 100 | 200 |
| Gestion et révocation des autorisations | Oui | Oui | Oui | Oui |
| Assistance | Standard | Standard | Prioritaire | Prioritaire |

Le catalogue ne tranche pas les règles non fournies : cumul et report des
dotations mensuelles, date de remise à zéro, cumul avec achats, règle Free
« Standard », interaction des Boosts avec les rangs Discovery. Ces choix
doivent être fixés avant de changer les autorisations serveur concernées.

## Premier contact Platinum : contrat produit

Le premier message ouvre directement une conversation sans acceptation
préalable. Au retour du destinataire, présenter une seule fois le popup
prioritaire et permettre l'accès à cette conversation. Aucun renvoi du même
expéditeur au même destinataire ne doit recréer ce popup, même après suppression
de la conversation. Les blocages et restrictions de modération restent prioritaires.

| Action du destinataire | Information de l'expéditeur |
| --- | --- |
| Pas de consultation | Message envoyé |
| Consultation effective | Message lu |
| Réponse | Notification de nouveau message |
| Clic explicite sur Ignorer | Contact ignoré + notification unique |
| Blocage | Contact désormais indisponible |
| Signalement | Aucune information sur le signalement |

L'absence de réponse ne déclenche jamais un refus ni un compte à rebours.
Le signalement doit rester confidentiel, y compris dans les données accessibles
à l'expéditeur et les événements Realtime, et pas seulement dans l'interface.
Un signalement accompagné d'un blocage n'expose que l'indisponibilité générique.

Notification : « Votre premier contact a été ignoré. » Puis
« Rosa a choisi de ne pas donner suite à votre premier message. Découvrez
d'autres profils compatibles avec vos préférences. » Le prénom doit provenir
du profil réel. Action : « Découvrir d'autres profils ».

Conversation : statut « Contact ignoré », texte « Le destinataire a choisi de
ne pas poursuivre cet échange. » La fermeture de l'envoi après Ignorer et la
réouverture uniquement à l'initiative du destinataire restent une **recommandation
à confirmer**, distincte du suivi commercial demandé. Aucun de ces comportements
de messagerie n'est activé par le catalogue préparatoire lui-même. Leur
implémentation séparée est décrite dans le document de premier contact.

## Préparation Stripe et travaux de raccordement

Les clés de recherche proposées `maplov_v2_<offre>_<devise>` sont distinctes
des clés existantes : aucun ancien prix n'est transféré ou archivé par cette
préparation. Les forfaits récurrents utilisent `interval=month` avec
`interval_count=1/3/6/12`. Les prépayés utilisent un prix unique et une durée
d'adhésion exprimée en mois calendaires ; ne jamais les traiter comme des packs
consommables ou supposer qu'un mois vaut 30 jours.

Les montants Stripe sont exprimés en unités mineures : 29,99 CAD devient 2999 ;
10 000 XAF reste 10000. L'acceptation de XAF doit être vérifiée pour le compte
marchand effectif. La politique des taxes doit être validée avant publication.
Sources : [Prices Stripe](https://docs.stripe.com/api/prices/create),
[devises Stripe](https://docs.stripe.com/currencies),
[forfaits Google Play](https://developer.android.com/google/play/billing/subscriptions).

Le raccordement nécessite encore :

1. Ajouter Platinum à l'enum PostgreSQL et aux contrôles de droits, avec des
   migrations append-only et des tests RLS. Préserver les anciens droits et
   restaurations Elite/VIP. Ajouter les dotations mensuelles idempotentes.
2. Adapter la vérification Google aux nouveaux produits, sélectionner le bon
   base plan et son offre éligible, puis tester achats, prépayés et restaurations.
   Vérifier les achats ponctuels sur le serveur avant de créditer les droits.
3. Adapter le checkout, sa table, la vérification des prix et les webhooks aux
   24 forfaits, aux deux devises et aux prépayés calendaires. L'actuel handler des
   paiements uniques ne sait pas activer un abonnement prépayé.
4. Étendre la synchronisation Stripe de manière compatible et effectuer la
   recette sandbox (renouvellement, expiration, remboursement, rejeu, concurrence).
5. Raccorder l'interface bilingue et les contrôles serveur Platinum : découverte,
   Jardin secret, premier contact, confidentialité du signalement et notifications.

Ne pas brancher ce catalogue à `PurchaseService`, à `productFor` ou à
`sync-stripe-catalog` avant ces étapes : ces composants utilisent encore le
catalogue historique. Ajouter les prix seuls permettrait de vendre un niveau
que les permissions serveur actuelles ne reconnaissent pas.
