$packageName = "com.shikshaniketan.app"
$hexSignature = "A1714E24759CC49D45943CC158A9BE586D4D97BD"
$input = "$packageName $hexSignature"
$sha256 = [System.Security.Cryptography.SHA256]::Create()
$bytes = [System.Text.Encoding]::UTF8.GetBytes($input)
$hash = $sha256.ComputeHash($bytes)
$base64 = [Convert]::ToBase64String($hash)
Write-Output $base64.Substring(0, 11)
