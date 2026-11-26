
# MaksIT - AD Onboarding

Import-Module ActiveDirectory

$ErrorActionPreference = "Stop"

# Las JSON fran Downloads
$jsonPath = Join-Path $env:USERPROFILE "Downloads\users.json"

if (-not (Test-Path $jsonPath)) {
    Write-Host "ERROR: users.json not found." -ForegroundColor Red
    exit
}

$user = Get-Content $jsonPath -Raw -Encoding UTF8 | ConvertFrom-Json

# Hamta information
$firstName = $user.firstName.Trim()
$lastName = $user.lastName.Trim()
$accountType = $user.accountType
$department = $user.department
$role = $user.role
$managerName = $user.manager

# Kontrollera obligatoriska falt
if (!$firstName -or !$lastName -or !$accountType -or !$department -or !$role -or !$managerName) {
    Write-Host "ERROR: Missing information in JSON." -ForegroundColor Red
    exit
}

# Skapa OU-sokvag
$domainDN = "DC=MaksIT,DC=local"
$ouPath = "OU=Users,OU=$department,OU=$accountType,$domainDN"

# Skapa gruppnamn
$departmentGroup = "$department-$accountType"
$roleGroup = "$department-$accountType-$role"

try {
    # Kontrollera att OU finns
    Get-ADOrganizationalUnit -Identity $ouPath | Out-Null

    # Kontrollera att grupper finns
    $group1 = Get-ADGroup -Identity $departmentGroup
    $group2 = Get-ADGroup -Identity $roleGroup

    # Hitta ansvarig
    $manager = Get-ADUser -Filter "SamAccountName -eq '$managerName' -or Name -eq '$managerName'" -ErrorAction SilentlyContinue

    while (!$manager) {
        Write-Host ""
        Write-Host "Manager '$managerName' hittades inte." -ForegroundColor Red
        $managerName = Read-Host "Ange korrekt namn pa ansvarig"

        $manager = Get-ADUser -Filter "SamAccountName -eq '$managerName' -or Name -eq '$managerName'" -ErrorAction SilentlyContinue
    }

    # Skapa unikt anvandarnamn med punkt
    $baseUsername = "$firstName.$lastName" -replace '[^a-zA-Z0-9.]', ''
    $baseUsername = $baseUsername.ToLower()

    $username = $baseUsername
    $counter = 1

    while (Get-ADUser -Filter "SamAccountName -eq '$username'" -ErrorAction SilentlyContinue) {
        $username = "$baseUsername$counter"
        $counter++
    }

    # Generera losenord
    $characters = "abcdefghijkmnopqrstuvwxyzABCDEFGHJKLMNPQRSTUVWXYZ23456789!@#$%&*"
    $passwordChars = @("A", "a", "7", "!")

    for ($i = 0; $i -lt 12; $i++) {
        $passwordChars += $characters[(Get-Random -Minimum 0 -Maximum $characters.Length)]
    }

    $password = -join ($passwordChars | Sort-Object { Get-Random })
    $securePassword = ConvertTo-SecureString $password -AsPlainText -Force

    # Skapa anvandarkonto
    New-ADUser `
        -Name "$firstName $lastName" `
        -DisplayName "$firstName $lastName" `
        -GivenName $firstName `
        -Surname $lastName `
        -SamAccountName $username `
        -UserPrincipalName "$username@MaksIT.local" `
        -Path $ouPath `
        -AccountPassword $securePassword `
        -Enabled $true `
        -ChangePasswordAtLogon $true `
        -Title $role `
        -Description $role `
        -Department "$accountType-$department" `
        -Company "MaksIT" `
        -Manager $manager.DistinguishedName

    # Lagga till grupper
    Add-ADGroupMember -Identity $group1 -Members $username
    Add-ADGroupMember -Identity $group2 -Members $username

    # Visa resultat
    Write-Host ""
    Write-Host "USER CREATED SUCCESSFULLY" -ForegroundColor Green
    Write-Host "-------------------------"
    Write-Host "Name:       $firstName $lastName"
    Write-Host "Username:   $username"
    Write-Host "Department: $department"
    Write-Host "Role:       $role"
    Write-Host "Account:    $accountType"
    Write-Host "Password:   $password"
    Write-Host "Manager:    $($manager.Name)"
    Write-Host "Groups:     $departmentGroup, $roleGroup"
}
catch {
    Write-Host ""
    Write-Host "ERROR: $($_.Exception.Message)" -ForegroundColor Red
}
