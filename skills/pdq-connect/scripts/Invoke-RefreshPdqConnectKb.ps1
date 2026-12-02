#Requires -Version 5.1

<#
.SYNOPSIS
    Builds or refreshes the local PDQ Connect Help Center cache used by the skill.
.DESCRIPTION
    Retrieves English PDQ Connect articles, sections, and categories from the public
    Zendesk Help Center API. Each article is stored as Markdown, rendered source HTML,
    plain text, a JSON manifest, and locally downloaded embedded images. The script
    also generates a corpus index and aggregate manifest.
.PARAMETER OutputRoot
    Destination for the generated knowledge corpus. Defaults to references\kb in the
    pdq-connect skill directory.
.PARAMETER BaseUri
    PDQ Connect Help Center base URI.
.PARAMETER PerPage
    Number of API records requested per page.
.PARAMETER DelayMilliseconds
    Delay between article processing operations.
.PARAMETER Prune
    Removes local article folders whose IDs are no longer returned by the API.
.PARAMETER Force
    Rebuilds article bundles even when the local manifest has the same updated time.
.EXAMPLE
    .\Invoke-RefreshPdqConnectKb.ps1 -Confirm:$false
    Builds or refreshes the local cache without prompting.
.EXAMPLE
    .\Invoke-RefreshPdqConnectKb.ps1 -OutputRoot 'C:\Temp\pdq-connect-kb' -WhatIf
    Shows the destination write operation without changing files.
.OUTPUTS
    PSCustomObject describing the refreshed corpus.
.NOTES
    Uses only public, read-only Help Center endpoints. No PDQ tenant credentials are
    required or accepted.
#>

[CmdletBinding(SupportsShouldProcess = $true, ConfirmImpact = 'Medium')]
param(
    [Parameter()]
    [ValidateNotNullOrEmpty()]
    [string]$OutputRoot = (Join-Path -Path (Split-Path -Path $PSScriptRoot -Parent) -ChildPath 'references\kb'),

    [Parameter()]
    [ValidateNotNull()]
    [uri]$BaseUri = 'https://connect.pdq.com',

    [Parameter()]
    [ValidateRange(1, 100)]
    [int]$PerPage = 100,

    [Parameter()]
    [ValidateRange(0, 10000)]
    [int]$DelayMilliseconds = 100,

    [Parameter()]
    [switch]$Prune,

    [Parameter()]
    [switch]$Force
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

function ConvertTo-SafeSlug {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [AllowEmptyString()]
        [string]$Value
    )

    $slug = ($Value.ToLowerInvariant() -replace '[^a-z0-9]+', '-').Trim('-')
    if ([string]::IsNullOrWhiteSpace($slug)) {
        return 'article'
    }

    if ($slug.Length -gt 90) {
        return $slug.Substring(0, 90).Trim('-')
    }

    return $slug
}

function Get-PagedHelpCenterResource {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]$ResourceName
    )

    [System.Collections.Generic.List[object]]$items = @()
    $nextPage = '{0}/api/v2/help_center/en-us/{1}.json?per_page={2}' -f $BaseUri.AbsoluteUri.TrimEnd('/'), $ResourceName, $PerPage

    while (-not [string]::IsNullOrWhiteSpace($nextPage)) {
        Write-Verbose "Requesting $nextPage"
        $response = Invoke-RestMethod -Method Get -Uri $nextPage -Headers @{ Accept = 'application/json' } -TimeoutSec 60 -ErrorAction Stop
        $property = $response.PSObject.Properties[$ResourceName]
        if ($null -eq $property) {
            throw "Help Center response did not contain '$ResourceName'."
        }

        foreach ($item in $property.Value) {
            [void]$items.Add($item)
        }

        $nextPage = [string]$response.next_page
    }

    return $items
}

function Resolve-AbsoluteUri {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]$Value
    )

    $decodedValue = [System.Net.WebUtility]::HtmlDecode($Value)

    if ($decodedValue.StartsWith('//')) {
        return "https:$decodedValue"
    }

    $absolute = $null
    if ([uri]::TryCreate($decodedValue, [UriKind]::Absolute, [ref]$absolute)) {
        return $absolute.AbsoluteUri
    }

    return ([uri]::new($BaseUri, $decodedValue)).AbsoluteUri
}

function Get-ImageExtension {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]$ImageUri
    )

    $extension = [System.IO.Path]::GetExtension(([uri]$ImageUri).AbsolutePath).ToLowerInvariant()
    if ($extension -notin @('.png', '.jpg', '.jpeg', '.gif', '.webp', '.svg')) {
        return '.png'
    }

    return $extension
}

function ConvertFrom-HtmlToText {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [AllowEmptyString()]
        [string]$Html
    )

    $value = [regex]::Replace($Html, '(?is)<(script|style)\b[^>]*>.*?</\1>', '')
    $value = [regex]::Replace($value, '(?i)<br\s*/?>|</p>|</div>|</li>|</h[1-6]>', "`n")
    $value = [regex]::Replace($value, '(?s)<[^>]+>', '')
    $value = [System.Net.WebUtility]::HtmlDecode($value)
    $value = $value -replace "`r", ''
    $value = [regex]::Replace($value, '[ \t]+', ' ')
    $value = [regex]::Replace($value, "\n[ \t]+", "`n")
    $value = [regex]::Replace($value, "\n{3,}", "`n`n")
    return $value.Trim()
}

function ConvertFrom-HtmlToMarkdown {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [AllowEmptyString()]
        [string]$Html
    )

    $value = [regex]::Replace($Html, '(?is)<(script|style)\b[^>]*>.*?</\1>', '')
    $value = [regex]::Replace($value, '(?is)<img\b[^>]*?src=["''](?<src>.*?)["''][^>]*?(?:alt=["''](?<alt>.*?)["''])?[^>]*>', {
        param($match)
        $alt = [System.Net.WebUtility]::HtmlDecode($match.Groups['alt'].Value)
        if ([string]::IsNullOrWhiteSpace($alt)) { $alt = 'Image' }
        return "![$alt]($($match.Groups['src'].Value))"
    })
    $value = [regex]::Replace($value, '(?is)<a\b[^>]*?href=["''](?<href>.*?)["''][^>]*>(?<text>.*?)</a>', {
        param($match)
        $text = ConvertFrom-HtmlToText -Html $match.Groups['text'].Value
        if ([string]::IsNullOrWhiteSpace($text)) { $text = $match.Groups['href'].Value }
        return "[$text]($($match.Groups['href'].Value))"
    })

    for ($level = 6; $level -ge 1; $level--) {
        $prefix = '#' * $level
        $pattern = "(?is)<h$level\b[^>]*>(?<text>.*?)</h$level>"
        $value = [regex]::Replace($value, $pattern, {
            param($match)
            $text = ConvertFrom-HtmlToText -Html $match.Groups['text'].Value
            return "`n$prefix $text`n"
        })
    }

    $value = [regex]::Replace($value, '(?is)<li\b[^>]*>(?<text>.*?)</li>', {
        param($match)
        $text = ConvertFrom-HtmlToText -Html $match.Groups['text'].Value
        return "`n- $text"
    })
    $value = [regex]::Replace($value, '(?is)<(strong|b)\b[^>]*>(?<text>.*?)</\1>', '**${text}**')
    $value = [regex]::Replace($value, '(?is)<(em|i)\b[^>]*>(?<text>.*?)</\1>', '*${text}*')
    $value = [regex]::Replace($value, '(?i)<br\s*/?>|</p>|</div>|</ul>|</ol>|</table>|</tr>', "`n")
    $value = [regex]::Replace($value, '(?i)<(p|div|ul|ol|table|tr)\b[^>]*>', "`n")
    $value = [regex]::Replace($value, '(?is)<[^>]+>', '')
    $value = [System.Net.WebUtility]::HtmlDecode($value)
    $value = $value -replace "`r", ''
    $value = [regex]::Replace($value, '[ \t]+', ' ')
    $value = [regex]::Replace($value, "\n[ \t]+", "`n")
    $value = [regex]::Replace($value, "\n{3,}", "`n`n")
    return $value.Trim()
}

function Save-Utf8File {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]$LiteralPath,

        [Parameter(Mandatory = $true)]
        [AllowEmptyString()]
        [string]$Value
    )

    [System.IO.File]::WriteAllText($LiteralPath, $Value, [System.Text.UTF8Encoding]::new($false))
}

$resolvedOutputRoot = [System.IO.Path]::GetFullPath($OutputRoot)
if (-not $PSCmdlet.ShouldProcess($resolvedOutputRoot, 'Refresh the PDQ Connect Help Center corpus')) {
    return
}

$articlesRoot = Join-Path -Path $resolvedOutputRoot -ChildPath 'articles'
$imagesSaved = 0
$imagesFailed = 0
$refreshedAt = [DateTime]::UtcNow
$null = New-Item -Path $articlesRoot -ItemType Directory -Force

Write-Information 'Retrieving PDQ Connect Help Center metadata.' -InformationAction Continue
$categories = @(Get-PagedHelpCenterResource -ResourceName 'categories')
$sections = @(Get-PagedHelpCenterResource -ResourceName 'sections')
$articles = @(Get-PagedHelpCenterResource -ResourceName 'articles' | Where-Object { -not [bool]$_.draft })

$categoryById = @{}
foreach ($category in $categories) {
    $categoryById[[string]$category.id] = $category
}

$sectionById = @{}
foreach ($section in $sections) {
    $sectionById[[string]$section.id] = $section
}

[System.Collections.Generic.List[object]]$manifestArticles = @()
$currentIds = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)

foreach ($article in ($articles | Sort-Object -Property title)) {
    $articleId = [string]$article.id
    [void]$currentIds.Add($articleId)
    $slug = ConvertTo-SafeSlug -Value ([string]$article.title)
    $articleFolder = Join-Path -Path $articlesRoot -ChildPath "$articleId-$slug"
    $imagesFolder = Join-Path -Path $articleFolder -ChildPath 'images'
    $existingManifestPath = Join-Path -Path $articleFolder -ChildPath 'manifest.json'

    if (-not $Force -and (Test-Path -LiteralPath $existingManifestPath -PathType Leaf)) {
        try {
            $existingManifest = Get-Content -LiteralPath $existingManifestPath -Raw | ConvertFrom-Json
            $existingImageFailures = @($existingManifest.Images | Where-Object { -not $_.Saved }).Count
            if ([string]$existingManifest.UpdatedAt -eq [string]$article.updated_at -and $existingImageFailures -eq 0) {
                [void]$manifestArticles.Add([pscustomobject]@{
                    Id = [long]$article.id
                    Title = [string]$article.title
                    Category = [string]$existingManifest.Category
                    Section = [string]$existingManifest.Section
                    UpdatedAt = [string]$article.updated_at
                    SourceUrl = [string]$article.html_url
                    LocalPath = "articles/$articleId-$slug/article.md"
                    ImageCount = [int]$existingManifest.ImageCount
                })
                $imagesSaved += @($existingManifest.Images | Where-Object { $_.Saved }).Count
                $imagesFailed += @($existingManifest.Images | Where-Object { -not $_.Saved }).Count
                Write-Verbose "Article $articleId is current; retaining its existing bundle."
                continue
            }
        }
        catch {
            Write-Warning "Existing manifest for article $articleId could not be read and will be rebuilt. $($_.Exception.Message)"
        }
    }

    $null = New-Item -Path $imagesFolder -ItemType Directory -Force

    $localizedHtml = [string]$article.body
    [System.Collections.Generic.List[object]]$imageManifest = @()
    $imageMatches = [regex]::Matches($localizedHtml, '(?is)<img\b[^>]*?src=["''](?<src>.*?)["''][^>]*>')
    $imageIndex = 0
    $seenImages = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)

    foreach ($imageMatch in $imageMatches) {
        $sourceValue = $imageMatch.Groups['src'].Value
        if ([string]::IsNullOrWhiteSpace($sourceValue) -or $sourceValue.StartsWith('data:')) {
            continue
        }

        $sourceUri = Resolve-AbsoluteUri -Value $sourceValue
        if (-not $seenImages.Add($sourceUri)) {
            continue
        }

        $imageIndex++
        $extension = Get-ImageExtension -ImageUri $sourceUri
        $imageName = 'image-{0:d3}{1}' -f $imageIndex, $extension
        $imagePath = Join-Path -Path $imagesFolder -ChildPath $imageName
        $relativeImagePath = "images/$imageName"
        $saved = $false
        $errorMessage = $null

        try {
            $imageHeaders = @{
                'User-Agent' = 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) PDQConnectSkillDocs/1.0'
                Accept = 'image/avif,image/webp,image/apng,image/svg+xml,image/*,*/*;q=0.8'
            }
            Invoke-WebRequest -Uri $sourceUri -OutFile $imagePath -Headers $imageHeaders -UseBasicParsing -TimeoutSec 60 -ErrorAction Stop
            $saved = $true
            $imagesSaved++
            $localizedHtml = $localizedHtml.Replace($sourceValue, $relativeImagePath)
        }
        catch {
            $imagesFailed++
            $errorMessage = $_.Exception.Message
            Write-Warning "Could not download image '$sourceUri' for article $articleId. $errorMessage"
        }

        [void]$imageManifest.Add([pscustomobject]@{
            SourceUrl = $sourceUri
            LocalPath = if ($saved) { $relativeImagePath } else { $null }
            Saved = $saved
            Error = $errorMessage
        })
    }

    $section = $sectionById[[string]$article.section_id]
    $category = if ($null -ne $section) { $categoryById[[string]$section.category_id] } else { $null }
    $markdownBody = ConvertFrom-HtmlToMarkdown -Html $localizedHtml
    $plainText = ConvertFrom-HtmlToText -Html ([string]$article.body)
    $articleMarkdown = @(
        "# $($article.title)"
        ''
        "- Source: $($article.html_url)"
        "- Article ID: $articleId"
        "- Category: $(if ($null -ne $category) { $category.name } else { 'Unknown' })"
        "- Section: $(if ($null -ne $section) { $section.name } else { 'Unknown' })"
        "- Created: $($article.created_at)"
        "- Updated: $($article.updated_at)"
        "- Retrieved: $($refreshedAt.ToString('o'))"
        ''
        $markdownBody
        ''
    ) -join "`r`n"

    $articleManifest = [ordered]@{
        Id = [long]$article.id
        Title = [string]$article.title
        SourceUrl = [string]$article.html_url
        ApiUrl = [string]$article.url
        Category = if ($null -ne $category) { [string]$category.name } else { $null }
        CategoryId = if ($null -ne $category) { [long]$category.id } else { $null }
        Section = if ($null -ne $section) { [string]$section.name } else { $null }
        SectionId = [long]$article.section_id
        CreatedAt = [string]$article.created_at
        UpdatedAt = [string]$article.updated_at
        RetrievedAt = $refreshedAt.ToString('o')
        ImageCount = $imageManifest.Count
        Images = $imageManifest
    }

    Save-Utf8File -LiteralPath (Join-Path $articleFolder 'article.md') -Value $articleMarkdown
    Save-Utf8File -LiteralPath (Join-Path $articleFolder 'source.html') -Value $localizedHtml
    Save-Utf8File -LiteralPath (Join-Path $articleFolder 'text.txt') -Value $plainText
    Save-Utf8File -LiteralPath (Join-Path $articleFolder 'manifest.json') -Value ($articleManifest | ConvertTo-Json -Depth 20)

    [void]$manifestArticles.Add([pscustomobject]@{
        Id = [long]$article.id
        Title = [string]$article.title
        Category = $articleManifest.Category
        Section = $articleManifest.Section
        UpdatedAt = [string]$article.updated_at
        SourceUrl = [string]$article.html_url
        LocalPath = "articles/$articleId-$slug/article.md"
        ImageCount = $imageManifest.Count
    })

    if ($DelayMilliseconds -gt 0) {
        Start-Sleep -Milliseconds $DelayMilliseconds
    }
}

if ($Prune) {
    $localFolders = Get-ChildItem -LiteralPath $articlesRoot -Directory
    foreach ($localFolder in $localFolders) {
        if ($localFolder.Name -match '^(?<id>\d+)-' -and -not $currentIds.Contains($Matches['id'])) {
            Remove-Item -LiteralPath $localFolder.FullName -Recurse -Force
            Write-Information "Pruned retired article folder '$($localFolder.Name)'." -InformationAction Continue
        }
    }
}

[System.Collections.Generic.List[string]]$indexLines = @()
[void]$indexLines.Add('# PDQ Connect official documentation index')
[void]$indexLines.Add('')
[void]$indexLines.Add("Retrieved from the PDQ Connect Help Center API on $($refreshedAt.ToString('yyyy-MM-dd HH:mm:ss')) UTC.")
[void]$indexLines.Add('Search this file first, then open only the matching local article Markdown files.')
[void]$indexLines.Add('')

$groupedCategories = $manifestArticles | Group-Object -Property Category | Sort-Object -Property Name
foreach ($categoryGroup in $groupedCategories) {
    [void]$indexLines.Add("## $($categoryGroup.Name)")
    [void]$indexLines.Add('')
    $groupedSections = $categoryGroup.Group | Group-Object -Property Section | Sort-Object -Property Name
    foreach ($sectionGroup in $groupedSections) {
        [void]$indexLines.Add("### $($sectionGroup.Name)")
        [void]$indexLines.Add('')
        foreach ($item in ($sectionGroup.Group | Sort-Object -Property Title)) {
            [void]$indexLines.Add("- [$($item.Title)]($($item.LocalPath)) - [official source]($($item.SourceUrl)) - updated $($item.UpdatedAt)")
        }
        [void]$indexLines.Add('')
    }
}

$corpusManifest = [ordered]@{
    Source = "$($BaseUri.AbsoluteUri.TrimEnd('/'))/hc/en-us/categories/9015154341787-Documentation"
    ApiEndpoint = "$($BaseUri.AbsoluteUri.TrimEnd('/'))/api/v2/help_center/en-us/articles.json"
    RetrievedAt = $refreshedAt.ToString('o')
    ArticleCount = $manifestArticles.Count
    CategoryCount = $categories.Count
    SectionCount = $sections.Count
    ImagesSaved = $imagesSaved
    ImagesFailed = $imagesFailed
    Articles = $manifestArticles
}

Save-Utf8File -LiteralPath (Join-Path $resolvedOutputRoot 'INDEX.md') -Value ($indexLines -join "`r`n")
Save-Utf8File -LiteralPath (Join-Path $resolvedOutputRoot 'manifest.json') -Value ($corpusManifest | ConvertTo-Json -Depth 20)

[pscustomobject]@{
    OutputRoot = $resolvedOutputRoot
    RetrievedAt = $refreshedAt
    ArticleCount = $manifestArticles.Count
    CategoryCount = $categories.Count
    SectionCount = $sections.Count
    ImagesSaved = $imagesSaved
    ImagesFailed = $imagesFailed
    IndexPath = Join-Path $resolvedOutputRoot 'INDEX.md'
    ManifestPath = Join-Path $resolvedOutputRoot 'manifest.json'
}
