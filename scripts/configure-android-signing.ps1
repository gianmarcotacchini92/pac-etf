# PAC ETF only. Run locally in PowerShell; never commit or transmit the keystore.
[CmdletBinding()]
param([string]$KeyDirectory=(Join-Path $HOME 'PAC-ETF-signing'))
$ErrorActionPreference='Stop'
$repo='gianmarcotacchini92/pac-etf'
$branch='v2-supabase'
$alias='pac-etf'
$pinPath='.github/pac-android-signing-cert.sha256'
if(-not (Get-Command keytool -ErrorAction SilentlyContinue)){throw 'JDK/keytool non trovato nel PATH.'}
if(-not (Get-Command gh -ErrorAction SilentlyContinue)){throw 'Installa GitHub CLI e accedi con gh auth login.'}
& gh auth status
if($LASTEXITCODE -ne 0){throw 'GitHub CLI non autenticata. Esegui gh auth login.'}
$head=& gh api "repos/$repo/branches/$branch" --jq '.commit.sha'
if($LASTEXITCODE -ne 0 -or $head -notmatch '^[0-9a-f]{40}$'){throw 'Branch PAC ETF non accessibile.'}
$directory=[IO.Path]::GetFullPath($KeyDirectory)
New-Item -ItemType Directory -Force -Path $directory | Out-Null
$keystore=Join-Path $directory 'pac-etf.jks'
$temp=Join-Path ([IO.Path]::GetTempPath()) ('pac-sign-'+[Guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $temp | Out-Null
$cert=Join-Path $temp 'public.der'
$payload=Join-Path $temp 'pin.json'
function Get-Plain([Security.SecureString]$s){
 $ptr=[Runtime.InteropServices.Marshal]::SecureStringToBSTR($s)
 try{return [Runtime.InteropServices.Marshal]::PtrToStringBSTR($ptr)}finally{[Runtime.InteropServices.Marshal]::ZeroFreeBSTR($ptr)}
}
function Assert-Exit([string]$action){if($LASTEXITCODE -ne 0){throw "$action non riuscita."}}
function Set-Secret([string]$name,[string]$value){
 # Standard input, not process arguments; never echo secret values.
 $value | & gh secret set $name --repo $repo
 Assert-Exit "Configurazione $name"
}
try{
 $new=-not (Test-Path -LiteralPath $keystore)
 $knownSecrets=& gh secret list --repo $repo --json name
 Assert-Exit 'Verifica segreti esistenti'
 $signingSecrets=@(($knownSecrets|ConvertFrom-Json)|Where-Object {$_.name -like 'PAC_ANDROID_*'})
 $existingPin=& gh api ("repos/$repo/contents/$pinPath"+"?ref=$branch") --jq '.content' 2>$null
 $pinPresent=($LASTEXITCODE -eq 0)
 if($new -and ($pinPresent -or $signingSecrets.Count -gt 0)){throw 'Firma remota gia esistente: recupera il JKS originale. Non generarne uno nuovo.'}
 if(-not $pinPresent -and $signingSecrets.Count -gt 0){throw 'Segreti di firma presenti senza fingerprint verificabile. Controlla GitHub prima di continuare.'}
 if($new){
   Write-Host "Nuova chiave esclusiva PAC ETF: $keystore"
   if((Read-Host 'Digita CREA per creare la chiave') -cne 'CREA'){throw 'Operazione annullata.'}
 }else{Write-Host "Riutilizzo chiave esistente: $keystore"}
 $secure=Read-Host 'Password keystore PAC ETF (almeno 16 caratteri)' -AsSecureString
 $pw=Get-Plain $secure
 if($pw.Length -lt 16 -or $pw -notmatch '^[!-~]+
 if($new){
   $again=Get-Plain (Read-Host 'Ripeti password' -AsSecureString)
   if($pw -cne $again){throw 'Password non coincidenti.'}
   $again=$null
 }
 $env:PAC_LOCAL_STORE_PASSWORD=$pw
 if($new){
  & keytool -genkeypair -keystore $keystore -alias $alias -storetype JKS -keyalg RSA -keysize 3072 -validity 18250 -dname 'CN=PAC ETF, O=Personal, C=IT' -storepass:env PAC_LOCAL_STORE_PASSWORD -keypass:env PAC_LOCAL_STORE_PASSWORD
  Assert-Exit 'Creazione chiave'
 }
 & keytool -exportcert -keystore $keystore -alias $alias -storepass:env PAC_LOCAL_STORE_PASSWORD -file $cert
 Assert-Exit 'Estrazione certificato pubblico'
 & keytool -certreq -keystore $keystore -alias $alias -storepass:env PAC_LOCAL_STORE_PASSWORD -keypass:env PAC_LOCAL_STORE_PASSWORD -file (Join-Path $temp 'verify.csr')
 Assert-Exit 'Verifica password della chiave privata'
 $fingerprint=(Get-FileHash -LiteralPath $cert -Algorithm SHA256).Hash.ToLowerInvariant()
 # Read existing public pin before changing secrets; never replace a different pin.
 $pinUri="repos/$repo/contents/$pinPath" + "?ref=$branch"
 $old=& gh api $pinUri --jq '.content' 2>$null
 if($LASTEXITCODE -eq 0){
  $oldHash=[Text.Encoding]::UTF8.GetString([Convert]::FromBase64String(($old -join ''))).Trim().ToLowerInvariant()
  if($oldHash -ne $fingerprint){throw 'Fingerprint diverso da quello già registrato. NON sostituire la firma.'}
 }else{
  # Confirm repository and branch still accessible; only create, never overwrite.
  & gh api "repos/$repo/branches/$branch" --jq '.name' | Out-Null
  Assert-Exit 'Verifica branch'
  Write-Host "Fingerprint pubblico: $fingerprint"
  if((Read-Host 'Digita REGISTRA per salvare il fingerprint pubblico su GitHub') -cne 'REGISTRA'){throw 'Operazione annullata.'}
  $encoded=[Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes($fingerprint+[char]10))
  @{message='chore: pin permanent PAC ETF Android signing certificate';content=$encoded;branch=$branch}|ConvertTo-Json -Compress|Set-Content -LiteralPath $payload -Encoding ascii
  & gh api -X PUT "repos/$repo/contents/$pinPath" --input $payload --jq '.commit.sha'
  Assert-Exit 'Registrazione fingerprint'
 }
 Write-Host 'Prima di continuare, conserva una copia del file JKS su un supporto indipendente e la password in un password manager.'
 $copyPath=Read-Host 'Percorso completo della copia indipendente del file JKS'
 if(-not (Test-Path -LiteralPath $copyPath -PathType Leaf)){throw 'Copia non trovata.'}
 if([IO.Path]::GetFullPath($copyPath) -ieq [IO.Path]::GetFullPath($keystore)){throw 'La copia deve essere un file distinto.'}
 if((Get-FileHash -LiteralPath $copyPath -Algorithm SHA256).Hash -ne (Get-FileHash -LiteralPath $keystore -Algorithm SHA256).Hash){throw 'La copia non coincide con la chiave originale.'}
 if((Read-Host 'Digita BACKUP per confermare che la copia e su un supporto indipendente') -cne 'BACKUP'){throw 'Configurazione interrotta: conserva la chiave e ripeti lo script.'}
 Set-Secret 'PAC_ANDROID_KEYSTORE_BASE64' ([Convert]::ToBase64String([IO.File]::ReadAllBytes($keystore)))
 Set-Secret 'PAC_ANDROID_STORE_PASSWORD' $pw
 Set-Secret 'PAC_ANDROID_KEY_ALIAS' $alias
 Set-Secret 'PAC_ANDROID_KEY_PASSWORD' $pw
 Write-Host "Firma configurata. Fingerprint pubblico: $fingerprint"
 if((Read-Host 'Digita BUILD per avviare la compilazione stabile') -ceq 'BUILD'){
   & gh workflow run pac-v2-preview.yml --repo $repo --ref $branch -f stable_signing=true
   Assert-Exit 'Avvio workflow'
   Write-Host 'Verifica il risultato su https://github.com/gianmarcotacchini92/pac-etf/actions'
 }
}finally{
 Remove-Item Env:PAC_LOCAL_STORE_PASSWORD -ErrorAction SilentlyContinue
 $pw=$null;$again=$null;$secure=$null
 if(Test-Path -LiteralPath $temp){Remove-Item -LiteralPath $temp -Recurse -Force}
}
){throw 'Usa almeno 16 caratteri ASCII stampabili senza spazi.'}
 if($new){
   $again=Get-Plain (Read-Host 'Ripeti password' -AsSecureString)
   if($pw -cne $again){throw 'Password non coincidenti.'}
   $again=$null
 }
 $env:PAC_LOCAL_STORE_PASSWORD=$pw
 if($new){
  & keytool -genkeypair -keystore $keystore -alias $alias -storetype JKS -keyalg RSA -keysize 3072 -validity 18250 -dname 'CN=PAC ETF, O=Personal, C=IT' -storepass:env PAC_LOCAL_STORE_PASSWORD -keypass:env PAC_LOCAL_STORE_PASSWORD
  Assert-Exit 'Creazione chiave'
 }
 & keytool -exportcert -keystore $keystore -alias $alias -storepass:env PAC_LOCAL_STORE_PASSWORD -file $cert
 Assert-Exit 'Estrazione certificato pubblico'
 $fingerprint=(Get-FileHash -LiteralPath $cert -Algorithm SHA256).Hash.ToLowerInvariant()
 # Read existing public pin before changing secrets; never replace a different pin.
 $pinUri="repos/$repo/contents/$pinPath" + "?ref=$branch"
 $old=& gh api $pinUri --jq '.content' 2>$null
 if($LASTEXITCODE -eq 0){
  $oldHash=[Text.Encoding]::UTF8.GetString([Convert]::FromBase64String(($old -join ''))).Trim().ToLowerInvariant()
  if($oldHash -ne $fingerprint){throw 'Fingerprint diverso da quello già registrato. NON sostituire la firma.'}
 }else{
  # Confirm repository and branch still accessible; only create, never overwrite.
  & gh api "repos/$repo/branches/$branch" --jq '.name' | Out-Null
  Assert-Exit 'Verifica branch'
  Write-Host "Fingerprint pubblico: $fingerprint"
  if((Read-Host 'Digita REGISTRA per salvare il fingerprint pubblico su GitHub') -cne 'REGISTRA'){throw 'Operazione annullata.'}
  $encoded=[Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes($fingerprint+[char]10))
  @{message='chore: pin permanent PAC ETF Android signing certificate';content=$encoded;branch=$branch}|ConvertTo-Json -Compress|Set-Content -LiteralPath $payload -Encoding ascii
  & gh api -X PUT "repos/$repo/contents/$pinPath" --input $payload --jq '.commit.sha'
  Assert-Exit 'Registrazione fingerprint'
 }
 Write-Host 'Prima di continuare, conserva una copia del file JKS su un supporto indipendente e la password in un password manager.'
 if((Read-Host 'Digita BACKUP per confermare che hai salvato la copia') -cne 'BACKUP'){throw 'Configurazione interrotta: conserva la chiave e ripeti lo script.'}
 Set-Secret 'PAC_ANDROID_KEYSTORE_BASE64' ([Convert]::ToBase64String([IO.File]::ReadAllBytes($keystore)))
 Set-Secret 'PAC_ANDROID_STORE_PASSWORD' $pw
 Set-Secret 'PAC_ANDROID_KEY_ALIAS' $alias
 Set-Secret 'PAC_ANDROID_KEY_PASSWORD' $pw
 Write-Host "Firma configurata. Fingerprint pubblico: $fingerprint"
 if((Read-Host 'Digita BUILD per avviare la compilazione stabile') -ceq 'BUILD'){
   & gh workflow run pac-v2-preview.yml --repo $repo --ref $branch -f stable_signing=true
   Assert-Exit 'Avvio workflow'
   Write-Host 'Verifica il risultato su https://github.com/gianmarcotacchini92/pac-etf/actions'
 }
}finally{
 Remove-Item Env:PAC_LOCAL_STORE_PASSWORD -ErrorAction SilentlyContinue
 $pw=$null;$again=$null;$secure=$null
 if(Test-Path -LiteralPath $temp){Remove-Item -LiteralPath $temp -Recurse -Force}
}
