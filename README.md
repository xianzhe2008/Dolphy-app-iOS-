# Dolphy-app-iOS-

Dolphy est une boîte à outils iOS en SwiftUI, inspirée de Dolphy sur Android,
adaptée aux possibilités réelles d'un iPhone non jailbreaké.

## Fonctions (V4)

- **Scanner BLE** : appareils Bluetooth Low Energy proches, RSSI, services
  annoncés, données fabricant, connexion et exploration des services et
  caractéristiques GATT.
- **NFC** : lecture de tags NDEF (texte, URL, données brutes), écriture de
  texte ou d'URL sur les tags modifiables, historique local des lectures.
- **QR codes** : génération de QR texte/URL et Wi-Fi (SSID, mot de passe,
  sécurité, réseau masqué), partage du QR, scan de QR codes et codes-barres
  avec la caméra.
- **Télécommande Samsung TV** : connexion WebSocket locale à la TV et envoi
  des touches (marche/veille, volume, navigation…).
- Lampe torche, vibrations et interface sombre.

## Limites iOS

Certaines fonctions de la version Android ne sont pas possibles dans une app
iOS normale : émission infrarouge (pas d'émetteur IR sur iPhone), BLE
advertising avec payload fabricant libre, clavier/souris Bluetooth HID,
émulation NFC / clonage d'UID, RFID 125 kHz et plugins de code arbitraire.

La lecture NFC demande l'entitlement
`com.apple.developer.nfc.readersession.formats` (voir `Dolphy.entitlements`) ;
si l'IPA est resigné, il faut conserver cet entitlement pour que le NFC
fonctionne.

## Compiler

Le projet Xcode est généré avec [XcodeGen](https://github.com/yonaskolb/XcodeGen)
à partir de `Project.yml` :

```bash
xcodegen generate
open Dolphy.xcodeproj
```

Cible : iOS 17 minimum, Swift 5, bundle `com.roby.dolphy`.

Le workflow GitHub Actions (`.github/workflows/build.yml`) compile l'app en
Release sans signature et produit un `Dolphy.ipa` en artefact ; cet IPA doit
être resigné avant installation sur un iPhone.
