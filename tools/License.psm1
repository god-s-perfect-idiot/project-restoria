# License policy shared by Test-Recon.ps1, Test-License.ps1, and New-Conversion.ps1.
#
# What Restoria does with a source repo: copies and modifies it, rebuilds it as a XAP,
# and publishes the result (source + XAP) as a standalone repo. That needs the license to
# grant use, modification, and redistribution of modified copies.
#
#   permissive : grants all of it; keep the copyright notice and license text.
#   copyleft   : grants it if the conversion is published with source under the same terms.
#                A person must accept that (license.confirmed = true).
#   blocked    : no license, proprietary, non-commercial, or no-derivatives. Not allowed.
#   unreviewed : a license this table does not cover. A person must review it; not allowed here.

$script:Licenses = @{
    'MIT'          = @{ Class = 'permissive'; Match = @('Permission is hereby granted, free of charge') }
    'Apache-2.0'   = @{ Class = 'permissive'; Match = @('Apache License', 'Version 2\.0') }
    'BSD-2-Clause' = @{ Class = 'permissive'; Match = @('Redistribution and use in source and binary forms') }
    'BSD-3-Clause' = @{ Class = 'permissive'; Match = @('Redistribution and use in source and binary forms', 'Neither the name') }
    'ISC'          = @{ Class = 'permissive'; Match = @('Permission to use, copy, modify, and/or distribute this software for any purpose') }
    '0BSD'         = @{ Class = 'permissive'; Match = @('Permission to use, copy, modify, and/or distribute this software for any purpose') }
    'Zlib'         = @{ Class = 'permissive'; Match = @('Permission is granted to anyone to use this software for any purpose') }
    'Unlicense'    = @{ Class = 'permissive'; Match = @('This is free and unencumbered software') }
    'CC0-1.0'      = @{ Class = 'permissive'; Match = @('CC0 1\.0 Universal|Creative Commons Zero') }
    'MPL-2.0'      = @{ Class = 'copyleft';   Match = @('Mozilla Public License Version 2\.0') }
    'LGPL-2.1'     = @{ Class = 'copyleft';   Match = @('GNU LESSER GENERAL PUBLIC LICENSE', 'Version 2\.1') }
    'LGPL-3.0'     = @{ Class = 'copyleft';   Match = @('GNU LESSER GENERAL PUBLIC LICENSE', 'Version 3') }
    'GPL-2.0'      = @{ Class = 'copyleft';   Match = @('GNU GENERAL PUBLIC LICENSE', 'Version 2') }
    'GPL-3.0'      = @{ Class = 'copyleft';   Match = @('GNU GENERAL PUBLIC LICENSE', 'Version 3') }
    'AGPL-3.0'     = @{ Class = 'copyleft';   Match = @('GNU AFFERO GENERAL PUBLIC LICENSE', 'Version 3') }
}

# Text that overrides whatever else the file says (Commons Clause on an MIT file, for example).
$script:Restrictions = 'Commons Clause|non-?commercial (use|purposes?) only|solely for non-?commercial|(not|never) (be )?used for commercial|NoDerivatives?|NoDerivs|may not be (modified|redistributed)'

function ConvertTo-SpdxKey([string]$Spdx) {
    return ($Spdx.Trim() -replace '-(only|or-later)$', '' -replace '\+$', '')
}

# Returns the class a declared SPDX id must carry in recon.json.
function Get-LicenseClass([string]$Spdx) {
    if ($Spdx -in @('NONE', 'PROPRIETARY')) { return 'blocked' }
    if ($Spdx -match '(^|-)NC(-|$)') { return 'blocked' }   # CC-BY-NC-4.0 and friends
    if ($Spdx -match '(^|-)ND(-|$)') { return 'blocked' }   # CC-BY-ND-4.0 and friends
    $key = ConvertTo-SpdxKey $Spdx
    if ($script:Licenses.ContainsKey($key)) { return $script:Licenses[$key].Class }
    return 'unreviewed'
}

# Returns the fingerprint regexes every one of which must appear in the license file text.
function Get-LicenseFingerprint([string]$Spdx) {
    $key = ConvertTo-SpdxKey $Spdx
    if ($script:Licenses.ContainsKey($key)) { return @($script:Licenses[$key].Match) }
    return @()
}

function Get-LicenseRestrictionPattern { return $script:Restrictions }

Export-ModuleMember -Function ConvertTo-SpdxKey, Get-LicenseClass, Get-LicenseFingerprint, Get-LicenseRestrictionPattern
