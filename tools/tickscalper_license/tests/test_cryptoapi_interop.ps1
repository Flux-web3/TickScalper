param([Parameter(Mandatory=$true)][string]$FixtureDirectory)
$ErrorActionPreference = "Stop"
$source = @"
using System;
using System.Runtime.InteropServices;
public static class TickScalperCryptoApiInterop {
  [DllImport("advapi32.dll", CharSet=CharSet.Unicode, SetLastError=true)]
  public static extern bool CryptAcquireContextW(out IntPtr hProv, string container, string provider, uint providerType, uint flags);
  [DllImport("advapi32.dll", SetLastError=true)]
  public static extern bool CryptImportKey(IntPtr hProv, byte[] data, uint dataLength, IntPtr hPubKey, uint flags, out IntPtr hKey);
  [DllImport("advapi32.dll", SetLastError=true)]
  public static extern bool CryptCreateHash(IntPtr hProv, uint algorithm, IntPtr hKey, uint flags, out IntPtr hHash);
  [DllImport("advapi32.dll", SetLastError=true)]
  public static extern bool CryptHashData(IntPtr hHash, byte[] data, uint dataLength, uint flags);
  [DllImport("advapi32.dll", CharSet=CharSet.Unicode, SetLastError=true)]
  public static extern bool CryptVerifySignatureW(IntPtr hHash, byte[] signature, uint signatureLength, IntPtr hKey, string description, uint flags);
  [DllImport("advapi32.dll", SetLastError=true)]
  public static extern bool CryptDestroyHash(IntPtr hHash);
  [DllImport("advapi32.dll", SetLastError=true)]
  public static extern bool CryptDestroyKey(IntPtr hKey);
  [DllImport("advapi32.dll", SetLastError=true)]
  public static extern bool CryptReleaseContext(IntPtr hProv, uint flags);
}
"@
Add-Type -TypeDefinition $source
$blob = [IO.File]::ReadAllBytes((Join-Path $FixtureDirectory "publickey.blob"))
$payload = [IO.File]::ReadAllBytes((Join-Path $FixtureDirectory "payload.bin"))
$signature = [IO.File]::ReadAllBytes((Join-Path $FixtureDirectory "signature.bin"))
if ($blob.Length -ne 404 -or $signature.Length -ne 384) { throw "Unexpected fixture dimensions" }
$provider = [IntPtr]::Zero; $key = [IntPtr]::Zero; $hash = [IntPtr]::Zero
try {
  if (-not [TickScalperCryptoApiInterop]::CryptAcquireContextW([ref]$provider, $null, "Microsoft Enhanced RSA and AES Cryptographic Provider", 24, [Convert]::ToUInt32("F0000000",16))) { throw "CryptAcquireContextW failed: $([Runtime.InteropServices.Marshal]::GetLastWin32Error())" }
  if (-not [TickScalperCryptoApiInterop]::CryptImportKey($provider, $blob, [uint32]$blob.Length, [IntPtr]::Zero, 0, [ref]$key)) { throw "CryptImportKey failed: $([Runtime.InteropServices.Marshal]::GetLastWin32Error())" }
  if (-not [TickScalperCryptoApiInterop]::CryptCreateHash($provider, 0x0000800C, [IntPtr]::Zero, 0, [ref]$hash)) { throw "CryptCreateHash failed: $([Runtime.InteropServices.Marshal]::GetLastWin32Error())" }
  if (-not [TickScalperCryptoApiInterop]::CryptHashData($hash, $payload, [uint32]$payload.Length, 0)) { throw "CryptHashData failed: $([Runtime.InteropServices.Marshal]::GetLastWin32Error())" }
  if (-not [TickScalperCryptoApiInterop]::CryptVerifySignatureW($hash, $signature, [uint32]$signature.Length, $key, $null, 0)) { throw "CryptVerifySignatureW failed: $([Runtime.InteropServices.Marshal]::GetLastWin32Error())" }
  Write-Output "PASS: Windows CryptoAPI verifies the RSA-3072 PKCS#1 v1.5 SHA-256 signature."
}
finally {
  if ($hash -ne [IntPtr]::Zero) { [void][TickScalperCryptoApiInterop]::CryptDestroyHash($hash) }
  if ($key -ne [IntPtr]::Zero) { [void][TickScalperCryptoApiInterop]::CryptDestroyKey($key) }
  if ($provider -ne [IntPtr]::Zero) { [void][TickScalperCryptoApiInterop]::CryptReleaseContext($provider, 0) }
}
