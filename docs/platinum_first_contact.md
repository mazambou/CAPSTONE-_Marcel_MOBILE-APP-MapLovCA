# Premier contact Platinum

## Fonctionnement implémenté

Le premier message d'un compte dont le niveau effectif serveur est `platinum`
crée un premier contact privé. Les boutons Message existants depuis le profil
et la visionneuse photo ouvrent directement la conversation sans demande de
match ni étape d'acceptation supplémentaire.

L'application interroge les contacts prioritaires au retour au premier plan,
après la navigation authentifiée, lors des notifications et au heartbeat de
présence. Le destinataire peut ouvrir directement le chat, choisir Plus tard
ou cliquer explicitement sur Ignorer le premier contact. Un popup n'est réclamé
qu'une seule fois entre tous les appareils. Plus tard ne signifie pas Ignorer.
Plus tard laisse la conversation accessible dans la messagerie habituelle.

Le chat affiche le bandeau Premier contact Platinum. Le résultat est actualisé
toutes les cinq secondes quand le chat est au premier plan :

| Événement | Résultat |
| --- | --- |
| Message inséré | Message envoyé |
| Premier message chargé et affiché dans le chat du destinataire | Message lu |
| Réponse du destinataire | Réponse reçue et notification de message existante |
| Ignorer explicitement | Contact ignoré, notification unique et lien Découvrir d'autres profils |
| Blocage ou compte indisponible | Contact désormais indisponible |
| Signalement | Aucun statut ni notification supplémentaire pour l'expéditeur |

Le bouton Ignorer dans le chat explique que l'expéditeur sera informé avant
confirmation. Il n'apparaît que si le serveur l'autorise et si le destinataire
n'a pas déjà répondu. L'absence de réponse n'est jamais transformée en refus.

La fermeture de l'envoi après Ignorer reste une recommandation non appliquée,
conformément à la distinction faite lors de la validation. Les blocages
continuent de bloquer l'envoi pour tous les niveaux.

## Protection serveur

`private.platinum_first_contacts` n'est accessible ni aux rôles clients ni à
Realtime. Les procédures publiques retournent seulement la projection utile
aux deux participants. Elles ne consultent ni n'exposent les signalements.
Le dépôt privé enregistre l'expéditeur et le destinataire avec une contrainte
unique ; effacer et recréer une conversation ne réinitialise pas le premier
contact. Les lignes de suivi disparaissent à la suppression définitive d'un
compte, par les clés étrangères existantes.

L'envoi, le blocage et Ignorer utilisent le même verrou de paire. Ignorer
verrouille ensuite la ligne et insère la notification dans la même transaction :
deux requêtes concurrentes ne peuvent pas créer deux notifications. L'expéditeur
et les tiers ne peuvent pas ignorer le contact ni forger la consultation du
destinataire. Les signalements et avertissements décidés ultérieurement par
les modérateurs suivent leur workflow existant.

## Déploiement et activation

Deux migrations append-only sont nécessaires, dans cet ordre :

1. `202611270001_add_platinum_tier.sql` ajoute la valeur d'enum.
2. `202611270002_platinum_first_contact.sql` ajoute le registre, les procédures
   et le trigger. Elle empêche aussi la promotion VIP fondateur de rétrograder
   Platinum et étend l'attribution manuelle administrateur à ce niveau.

La première migration doit être validée dans sa propre transaction avant la
seconde. Les anciens parcours fonctionnent pendant le déploiement ; le client
tolère uniquement l'absence des nouvelles procédures, sans simuler de résultat.

Après déploiement du schéma puis du client, un administrateur peut attribuer
Platinum pour 30 jours dans Administration > Abonnements pour effectuer la
recette avec deux comptes de test. Les autorisations et l'audit existants de
cette attribution manuelle sont conservés. Ne pas commercialiser Platinum sur
cette seule base : le raccordement du catalogue Play/Stripe et les autres droits
Platinum restent distincts de ce changement.

Le 27 novembre 2026, les deux migrations ont été déployées sur le projet
Supabase lié `heqkgexzlhdnmrkuikle`. La vérification distante confirme les deux
versions, la valeur d'enum Platinum, le registre privé, les quatre procédures
publiques et le trigger actif. Le rôle `authenticated` ne peut pas lire le
registre directement. Une nouvelle prévisualisation de déploiement confirme
qu'aucune migration ne reste en attente.

La compilation de production Web réussit avec
`flutter build web --release --no-wasm-dry-run` et produit `build/web`.
Marcel effectue lui-même le commit et la mise à jour Cloudflare ; cette
intervention ne publie donc pas le client sur `maplov.ca`. Aucune attribution
réelle Platinum ni modification de la configuration des boutiques n'a été faite.

## Vérification

```bash
flutter analyze
flutter test
```

Exécuter également `supabase/tests/platinum_first_contact_test.sql` sur un
schéma de test contenant les migrations. Ses scénarios sont transactionnels et
annulés à la fin : isolation des participants, consultation réelle, idempotence,
confidentialité du signalement, blocage, réponse et recréation de conversation.
Les tests widgets dédiés sont dans `test/platinum_contact_test.dart`.
