<#
.SYNOPSIS
    Produce a standalone HTML inventory of an Active Directory forest.
.NOTES
    Created on    : 2026-12-01
    Last Modified : 2026-12-01
    Created by    : Daniele Catanesi             
    Filename      : Get-ADForestInventory.ps1
    Version       : 1.0.0           
#>


[CmdletBinding(DefaultParameterSetName = 'Live')]
param(
    [Parameter(Mandatory, ParameterSetName = 'Live')]
    [ValidateNotNullOrEmpty()]
    [string]$Server,

    [Parameter(Mandatory, ParameterSetName = 'Demo')]
    [switch]$Demo,

    [ValidateNotNullOrEmpty()]
    [string]$OutputPath = './AD-Forest-Inventory.html',

    [ValidateNotNullOrEmpty()]
    [string]$JsonPath
)

$ErrorActionPreference = 'Stop'

function Get-ForestSnapshot
{
    param([string]$Server)

    Import-Module ActiveDirectory
    $forest = Get-ADForest -Server $Server

    $domains = foreach ($domainName in ($forest.Domains | Sort-Object))
    {
        $domain = $null
        $controllers = @()
        $issues = @()

        # Target both queries explicitly. A failed query should leave visible
        # evidence in the report while the other domains are still collected.
        $domainQuery = @{
            Identity = $domainName
            Server   = $domainName
        }
        try
        {
            $domain = Get-ADDomain @domainQuery
        }
        catch
        {
            $issues += "Domain details: $($_.Exception.Message)"
        }

        $controllerQuery = @{
            Filter = '*'
            Server = $domainName
        }
        try
        {
            $controllers = @(Get-ADDomainController @controllerQuery |
                    Sort-Object Site, HostName |
                    Select-Object HostName, Site, OperatingSystem, IsReadOnly, IsGlobalCatalog)
        }
        catch
        {
            $issues += "Domain controllers: $($_.Exception.Message)"
        }

        [pscustomobject]@{
            Name        = $domainName
            NetBIOSName = $domain.NetBIOSName
            Mode        = [string]$domain.DomainMode
            Roles       = [ordered]@{
                'PDC Emulator'          = $domain.PDCEmulator
                'RID Master'            = $domain.RIDMaster
                'Infrastructure Master' = $domain.InfrastructureMaster
            }
            Controllers = $controllers
            Issues      = $issues
        }
    }

    [pscustomobject]@{
        SchemaVersion = 1
        Source        = $Server
        CollectedAt   = [datetime]::UtcNow.ToString('o')
        Name          = $forest.Name
        Mode          = [string]$forest.ForestMode
        Roles         = [ordered]@{
            'Schema Master'        = $forest.SchemaMaster
            'Domain Naming Master' = $forest.DomainNamingMaster
        }
        Sites         = @($forest.Sites | Sort-Object)
        Domains       = @($domains)
    }
}

function Get-DemoSnapshot
{
    # The demo works without RSAT and deliberately shows partial coverage.
    $root = 'example.test'
    $hostName = "dc01.$root"
    [pscustomobject]@{
        SchemaVersion = 1
        Source        = 'Synthetic demo'
        CollectedAt   = [datetime]::UtcNow.ToString('o')
        Name          = $root
        Mode          = 'Windows2016Forest'
        Roles         = [ordered]@{
            'Schema Master'        = $hostName
            'Domain Naming Master' = $hostName
        }
        Sites         = @('Central', 'West')
        Domains       = @(
            [pscustomobject]@{
                Name        = $root
                NetBIOSName = 'EXAMPLE'
                Mode        = 'Windows2016Domain'
                Roles       = [ordered]@{
                    'PDC Emulator'          = $hostName
                    'RID Master'            = $hostName
                    'Infrastructure Master' = $hostName
                }
                Controllers = @(
                    [pscustomobject]@{
                        HostName        = $hostName
                        Site            = 'Central'
                        OperatingSystem = 'Windows Server 2022'
                        IsReadOnly      = $false
                        IsGlobalCatalog = $true
                    }
                )
                Issues      = @()
            }
            [pscustomobject]@{
                Name        = "branch.$root"
                NetBIOSName = $null
                Mode        = $null
                Roles       = [ordered]@{}
                Controllers = @()
                Issues      = @('Domain details and controllers unavailable in this example.')
            }
        )
    }
}

function Format-HtmlText
{
    param($Value)
    if ([string]::IsNullOrEmpty([string]$Value))
    {
        return 'Unavailable'
    }
    [System.Net.WebUtility]::HtmlEncode([string]$Value)
}

function New-InventoryHtml
{
    param($Snapshot)

    $complete = @($Snapshot.Domains | Where-Object { $_.Issues.Count -eq 0 }).Count
    $controllers = @($Snapshot.Domains | ForEach-Object { $_.Controllers })
    $gcCount = @($controllers | Where-Object IsGlobalCatalog).Count

    # Counts refer to collected rows. When coverage is partial, the page
    # highlights that the observed counts may be lower than the forest totals.
    $coverageClass = 'complete'
    if ($complete -lt $Snapshot.Domains.Count)
    {
        $coverageClass = 'partial'
    }

    $forestName = Format-HtmlText $Snapshot.Name
    $mode = Format-HtmlText $Snapshot.Mode
    $source = Format-HtmlText $Snapshot.Source
    $timestamp = Format-HtmlText $Snapshot.CollectedAt
    $sites = ($Snapshot.Sites | ForEach-Object { Format-HtmlText $_ }) -join ', '
    $forestRoles = foreach ($role in $Snapshot.Roles.GetEnumerator())
    {
        "                    <dt>$(Format-HtmlText $role.Key)</dt>`n                    <dd>$(Format-HtmlText $role.Value)</dd>"
    }

    $sections = foreach ($domain in $Snapshot.Domains)
    {
        $name = Format-HtmlText $domain.Name
        $domainMode = Format-HtmlText $domain.Mode
        $netBIOS = Format-HtmlText $domain.NetBIOSName
        $warnings = foreach ($issue in $domain.Issues)
        {
            "                <p class='notice partial'>$(Format-HtmlText $issue)</p>"
        }
        $roles = foreach ($role in $domain.Roles.GetEnumerator())
        {
            "                    <dt>$(Format-HtmlText $role.Key)</dt>`n                    <dd>$(Format-HtmlText $role.Value)</dd>"
        }
        $controllerTable = '                <p>No controller rows collected.</p>'
        if ($domain.Controllers.Count -gt 0)
        {
            $rows = foreach ($dc in $domain.Controllers)
            {
                $cells = @($dc.HostName, $dc.Site, $dc.OperatingSystem, $dc.IsReadOnly, $dc.IsGlobalCatalog) |
                    ForEach-Object { "                                <td>$(Format-HtmlText $_)</td>" }
                "                            <tr>`n$($cells -join "`n")`n                            </tr>"
            }
            $controllerTable = @"
                <div class="scroll">
                    <table>
                        <caption>Domain controllers</caption>
                        <thead>
                            <tr>
                                <th scope="col">Host</th>
                                <th scope="col">Site</th>
                                <th scope="col">OS</th>
                                <th scope="col">Read-only</th>
                                <th scope="col">Global catalog</th>
                            </tr>
                        </thead>
                        <tbody>
$($rows -join "`n")
                        </tbody>
                    </table>
                </div>
"@
        }

        $domainWarnings = ($warnings | ForEach-Object { '    ' + $_ }) -join "`n"
        $domainRoles = ($roles | ForEach-Object { $_ -replace '(?m)^(?=.)', '    ' }) -join "`n"
        $domainTable = $controllerTable -replace '(?m)^(?=.)', '    '

        @"
            <details class="domain" open>
                <summary><h2>Domain: $name</h2></summary>
                <div class="domain-content">
$domainWarnings
                    <dl>
                        <dt>NetBIOS name</dt>
                        <dd>$netBIOS</dd>
                        <dt>Functional level</dt>
                        <dd>$domainMode</dd>
$domainRoles
                    </dl>
$domainTable
                </div>
            </details>
"@
    }

    @"
<!doctype html>
<html lang="en">
    <head>
        <meta charset="utf-8">
        <meta name="viewport" content="width=device-width, initial-scale=1">
        <title>AD Forest Inventory | $forestName</title>
        <style>
            :root { color-scheme: light; font: 16px/1.5 system-ui, sans-serif; color: #152536; background: #edf6f5; }
            body { margin: 0; }
            main { max-width: 70rem; margin: auto; padding: 1.5rem; }
            header { background: #132e43; border: 2px solid #438a83; color: #fff; padding: clamp(1.25rem, 4vw, 3rem); border-radius: 1rem; overflow-wrap: anywhere; }
            header p { color: #cbdce7; margin: .4rem 0; }
            h1 { font-size: clamp(1.75rem, 5vw, 3rem); line-height: 1.1; margin: .4rem 0 .9rem; }
            h2 { color: #185c57; margin: 0 0 1rem; overflow-wrap: anywhere; }
            section, .domain { background: white; border: 1px solid #c7e0dc; border-radius: .75rem; margin: 1rem 0; padding: 1.25rem; }
            .domain { padding: 0; }
            .domain summary { cursor: pointer; padding: 1rem 1.25rem; color: #185c57; overflow-wrap: anywhere; }
            .domain summary h2 { display: inline; margin: 0; }
            .domain summary:focus-visible { outline: 2px solid #438a83; outline-offset: 2px; border-radius: .75rem; }
            .domain[open] summary { border-bottom: 1px solid #c7e0dc; background: #f4faf9; border-radius: .75rem .75rem 0 0; }
            .domain-content { padding: 0 1.25rem 1.25rem; }
            .notice { padding: .75rem 1rem; border-radius: .45rem; }
            .complete { background: #daf2eb; color: #12584e; }
            .partial { background: #e0efed; color: #214f4c; border-inline-start: .25rem solid #438a83; }
            dl { display: grid; grid-template-columns: minmax(8rem, 13rem) minmax(0, 1fr); gap: .3rem 1rem; }
            dt { font-weight: 650; grid-column: 1; }
            dd { margin: 0; overflow-wrap: anywhere; }
            .scroll { overflow-x: auto; }
            table { border-collapse: collapse; width: 100%; }
            caption { text-align: left; font-weight: 700; padding: .65rem 0; }
            th, td { text-align: left; border-bottom: 1px solid #c7e0dc; padding: .65rem .75rem; }
            thead { background: #d9eeeb; }
            tbody tr:nth-child(even) { background: #f4faf9; }
        </style>
    </head>
    <body>
        <main>
            <header>
                <p>Active Directory forest inventory</p>
                <h1>$forestName</h1>
                <p>Source $source &middot; $timestamp</p>
            </header>
            <p class="notice $coverageClass">
                <strong>Coverage</strong> &middot; $complete of $($Snapshot.Domains.Count) domains fully collected
                &middot; $($controllers.Count) controllers observed &middot; $gcCount global catalogs observed
            </p>
            <section>
                <h2>Forest overview</h2>
                <dl>
                    <dt>Functional level</dt>
                    <dd>$mode</dd>
                    <dt>Sites</dt>
                    <dd>$sites</dd>
$($forestRoles -join "`n")
                </dl>
            </section>
$($sections -join "`n")
        </main>
    </body>
</html>
"@
}

$htmlFile = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($OutputPath)
if ($JsonPath)
{
    $jsonFile = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($JsonPath)
    if ($htmlFile -eq $jsonFile)
    {
        throw 'Specify different paths for the HTML report and JSON snapshot.'
    }
}

if ($Demo)
{
    $snapshot = Get-DemoSnapshot
}
else
{
    $snapshot = Get-ForestSnapshot -Server $Server
}

$html = New-InventoryHtml -Snapshot $snapshot
[System.IO.File]::WriteAllText($htmlFile, $html)
Write-Output $htmlFile

if ($JsonPath)
{
    $json = $snapshot | ConvertTo-Json -Depth 8
    [System.IO.File]::WriteAllText($jsonFile, $json)
    Write-Output $jsonFile
}
