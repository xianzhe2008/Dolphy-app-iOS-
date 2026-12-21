# Dolphy-app-iOS-

Dolphy est une boîte à outils iOS en SwiftUI, inspirée de Dolphy sur Android,
adaptée aux possibilités réelles d'un iPhone non jailbreaké.
L'interface prend tout l'écran, à la résolution native de l'iPhone
(écran de lancement déclaré dans `Info.plist`).

## Fonctions (V5)

- **Scanner BLE** : appareils Bluetooth Low Energy proches, RSSI, services
  annoncés, données fabricant, connexion et exploration GATT.
- **NFC** : lecture de tags NDEF, écriture texte/URL, historique local.
- **QR codes** : génération texte/URL et Wi-Fi, partage, scan caméra.
- **Réseau local (LAN)** : découverte Bonjour des appareils et services
  (AirPlay, Chromecast, imprimantes, SMB, SSH, HomeKit…), adresse IP de
  l'iPhone et test des ports courants d'un appareil de son propre réseau.
- **Dolphy Chat** : discussion à proximité entre iPhones avec Dolphy,
  sans internet ni compte (MultipeerConnectivity).
- **Cast et serveur local** : choix d'un appareil AirPlay et page web
  servie depuis l'iPhone, avec QR code d'accès.
- **Catalogue infrarouge** : codes IR de référence, favoris, copie et
  import de fichiers `.ir` au format Flipper.
- **Base de cartes NFC/RFID** : familles de cartes et support réel iPhone.
- **Appareil et utilitaires** : batterie, stockage, écran, luminosité,
  boussole, générateur de tonalité, SHA-256, Base64, UUID et mots de passe.
- **Télécommande Samsung TV** : connexion Wi-Fi confirmée par la réponse
  de la TV, token d'autorisation mémorisé, adresse IP mémorisée et touches
  étendues (chaînes, source, menu, guide, lecture…).
- Lampe torche, vibrations, couleur d'accent au choix et interface sombre
  plein écran.

## Limites iOS

Certaines fonctions Android restent impossibles dans une app iOS normale :
émission infrarouge (pas d'émetteur IR sur iPhone), BLE advertising avec
payload fabricant libre, clavier/souris Bluetooth HID, émulation NFC /
clonage d'UID, RFID 125 kHz, plugins de code arbitraire, ainsi que les
jammers et fonctions d'attaque, qui ne sont pas inclus.

La lecture NFC demande l'entitlement
`com.apple.developer.nfc.readersession.formats` (voir `Dolphy.entitlements`) ;
si l'IPA est resigné, il faut conserver cet entitlement.

## Compiler

Projet Xcode généré avec [XcodeGen](https://github.com/yonaskolb/XcodeGen)
à partir de `Project.yml` :

```bash
xcodegen generate
open Dolphy.xcodeproj
```

Cible : iOS 17 minimum, Swift 5, bundle `com.roby.dolphy`, version 5.0.

Le workflow GitHub Actions compile l'app en Release sans signature et
produit un `Dolphy.ipa` en artefact ; cet IPA doit être resigné avant
installation sur un iPhone.
