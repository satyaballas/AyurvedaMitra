# Copy the canonical food catalogue (app/data) into the Flutter app's bundled assets.
# Run after editing app/data/foods.json, and bump catalogue_version so phones reseed.
$root = Split-Path $PSScriptRoot -Parent
Copy-Item "$root\data\foods.json" "$root\mobile\assets\foods.json" -Force
Write-Host "Copied foods.json into mobile/assets"
