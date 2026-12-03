# Firma permanente Android — PAC ETF

La preview ha package it.pacetf.preview. La versione stabile usa it.pacetf.app. Non riutilizzare la firma di My Money Plan e non disinstallare l'app precedente prima della migrazione verificata.

## Configurazione locale (Windows)
- Utilizzare JDK 17 e keytool già configurati; verificare con `keytool -help`.
- Creare un keystore PAC ETF distinto, fuori dal repository, RSA 3072 bit e validità adeguata (es. 50 anni). Esempio:
  `keytool -genkeypair -v -keystore "$HOME\PAC-ETF-signing\pac-etf.jks" -alias pac-etf -keyalg RSA -keysize 3072 -validity 18250 -storetype JKS`
  Creare prima la cartella e limitarne l'accesso. Inserire password robuste nelle richieste interattive. Non metterle nella riga di comando, nelle chat o nel repository.
- Custodire copia verificata del keystore su un supporto indipendente, con password conservate separatamente in un password manager. Conservare il certificato pubblico SHA-256 ottenuto con `keytool -list -v -keystore ... -alias pac-etf`.
- Configurare quattro repository secrets GitHub: PAC_ANDROID_KEYSTORE_BASE64 (base64 del file, senza ritorni a capo), PAC_ANDROID_STORE_PASSWORD, PAC_ANDROID_KEY_ALIAS, PAC_ANDROID_KEY_PASSWORD. Usare Settings → Secrets and variables → Actions oppure gh CLI autenticata. Non stampare o pubblicare il base64 della chiave.
- Nel branch v2-supabase aggiungere il solo fingerprint pubblico SHA-256 (64 caratteri esadecimali) in `.github/pac-android-signing-cert.sha256`. Nessun file privato su GitHub.

## Build
Avviare workflow PAC ETF v2 preview, branch v2-supabase, stable_signing=true. Il workflow cambia package, genera APK, applica firma, verifica il certificato contro fingerprint pubblico e pubblica l'artefatto stabile solo in caso di esito positivo. La build normale rimane una preview. Verificare anche sul telefono installazione, apertura, MFA, backup e ripristino sintetico. La firma stabile non è configurata né collaudata finché questi passaggi non sono eseguiti.
