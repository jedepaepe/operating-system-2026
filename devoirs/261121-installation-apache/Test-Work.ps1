# vérifie que le site par défaut d'apache est bien installé et accessible à partir du navigateur web du PC hôte de la VM
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8

$cote = 0

function Test-ApacheDefaultSite {
    $cote = 0
    $response = Invoke-WebRequest -Uri "http://localhost:8080" -UseBasicParsing
    if ($response.StatusCode -eq 200) {
        if ($response.Content -match '(?i)<title>Apache2 Ubuntu Default Page: It works</title>') {
            Write-Host "Le site par défaut d'Apache est installé et accessible."
            $cote += 10
        }
        else {
            Write-Host "Un site est accessible mais le titre de la page ne correspond pas à celui attendu."
            $cote = +3
        }
    }
    else {
        Write-Host "Le site par défaut d'Apache n'est pas accessible. Code de statut: $($response.StatusCode)"
    }
    return $cote
}

$cote += Test-ApacheDefaultSite

Write-Host "Cote finale: $cote/10"
