<#
  Goddess of Heaven (Tenkai no Megami) v1.3 - English patch installer.

  RPG Maker VX Ace reads Data\ and Graphics\ out of Game.rgss3a whenever that
  archive is present and IGNORES loose files with the same names, so the
  translated files only take effect once the archive is out of the way.

  Install (run after copying the patch files into the game folder):
    1. unpacks every file from Game.rgss3a into the game folder, EXCEPT files
       that belong to this patch (listed in english-patch-files.txt), which are
       kept as they are; a loose file that differs from the archive copy is
       first backed up to _jp_backup\
    2. checks that every patch file is present with the expected SHA-256
    3. renames Game.rgss3a to Game.rgss3a.original (nothing is deleted)

  Uninstall (-Uninstall): renames Game.rgss3a.original back to Game.rgss3a,
  which makes the game read the original Japanese data again, and restores
  any file saved in _jp_backup\. Loose files are otherwise left in place.
#>
[CmdletBinding()]
param(
    [string]$GameDir = "",
    [switch]$Uninstall
)

$ErrorActionPreference = "Stop"
$here = Split-Path -Parent $MyInvocation.MyCommand.Path

function Say($msg)  { Write-Host "  $msg" }
function Good($msg) { Write-Host "  $msg" -ForegroundColor Green }
function Warn($msg) { Write-Host "  $msg" -ForegroundColor Yellow }
function Die($msg)  { Write-Host ""; Write-Host "  $msg" -ForegroundColor Red; Write-Host ""; exit 1 }

function Find-GameDir([string]$Hint) {
    $candidates = @()
    if ($Hint) { $candidates += $Hint }
    $candidates += $here
    $candidates += (Split-Path -Parent $here)
    foreach ($c in $candidates) {
        if (-not $c) { continue }
        if ((Test-Path -LiteralPath (Join-Path $c "Game.exe")) -and (Test-Path -LiteralPath (Join-Path $c "Game.ini"))) {
            return (Resolve-Path -LiteralPath $c).Path
        }
    }
    return $null
}

$rgssad = @'
using System;
using System.Collections.Generic;
using System.IO;
using System.Security.Cryptography;

public static class TenkaiRgssad {
    public class Entry { public string Name; public int Offset; public int Size; public uint Key; }

    static uint U32(byte[] a, ref int pos) {
        uint v = (uint)(a[pos] | (a[pos+1] << 8) | (a[pos+2] << 16) | (a[pos+3] << 24));
        pos += 4; return v;
    }

    public static List<Entry> Index(byte[] a) {
        if (a.Length < 12 || a[0] != 'R' || a[1] != 'G' || a[2] != 'S' || a[3] != 'S' ||
            a[4] != 'A' || a[5] != 'D' || a[6] != 0) throw new Exception("not an RGSSAD archive");
        if (a[7] != 3) throw new Exception("unsupported RGSSAD version " + a[7]);
        int pos = 8;
        uint key = unchecked(U32(a, ref pos) * 9 + 3);
        byte[] kb = BitConverter.GetBytes(key);
        var list = new List<Entry>();
        while (pos + 16 <= a.Length) {
            uint offset = U32(a, ref pos) ^ key;
            uint size = U32(a, ref pos) ^ key;
            uint dkey = U32(a, ref pos) ^ key;
            uint nlen = U32(a, ref pos) ^ key;
            if (offset == 0) break;
            if (nlen > 4096 || pos + nlen > a.Length) throw new Exception("corrupt entry table");
            byte[] nb = new byte[nlen];
            for (int i = 0; i < nlen; i++) nb[i] = (byte)(a[pos + i] ^ kb[i % 4]);
            pos += (int)nlen;
            list.Add(new Entry { Name = System.Text.Encoding.UTF8.GetString(nb).Replace('\\', '/'),
                                 Offset = (int)offset, Size = (int)size, Key = dkey });
        }
        return list;
    }

    public static byte[] Data(byte[] a, Entry e) {
        byte[] data = new byte[e.Size];
        Array.Copy(a, e.Offset, data, 0, e.Size);
        uint k = e.Key;
        for (int i = 0; i < data.Length; i += 4) {
            byte[] cur = BitConverter.GetBytes(k);
            for (int j = 0; j < 4 && i + j < data.Length; j++) data[i + j] ^= cur[j];
            k = unchecked(k * 7 + 3);
        }
        return data;
    }

    public static string Sha(byte[] d) {
        using (var s = SHA256.Create()) {
            return BitConverter.ToString(s.ComputeHash(d)).Replace("-", "").ToLowerInvariant();
        }
    }

    public static string ShaFile(string p) { return Sha(File.ReadAllBytes(p)); }

    // Returns {extracted, kept_patch, backed_up, unchanged}
    public static int[] Extract(string archive, string gameDir, HashSet<string> patchPaths, string backupDir) {
        byte[] a = File.ReadAllBytes(archive);
        string root = Path.GetFullPath(gameDir);
        int ext = 0, kept = 0, bak = 0, same = 0;
        foreach (var e in Index(a)) {
            string rel = e.Name;
            string full = Path.GetFullPath(Path.Combine(root, rel.Replace('/', Path.DirectorySeparatorChar)));
            if (!full.StartsWith(root + Path.DirectorySeparatorChar)) throw new Exception("unsafe entry: " + rel);
            if (patchPaths.Contains(rel.ToLowerInvariant())) { kept++; continue; }
            byte[] data = Data(a, e);
            if (File.Exists(full)) {
                byte[] cur = File.ReadAllBytes(full);
                if (Sha(cur) == Sha(data)) { same++; continue; }
                string b = Path.Combine(backupDir, rel.Replace('/', Path.DirectorySeparatorChar));
                if (!File.Exists(b)) {
                    Directory.CreateDirectory(Path.GetDirectoryName(b));
                    File.WriteAllBytes(b, cur);
                    bak++;
                }
            }
            Directory.CreateDirectory(Path.GetDirectoryName(full));
            File.WriteAllBytes(full, data);
            ext++;
        }
        return new int[] { ext, kept, bak, same };
    }
}
'@

Write-Host ""
Write-Host "  Goddess of Heaven (Tenkai no Megami) v1.3 - English patch" -ForegroundColor Cyan
Write-Host ""

$game = Find-GameDir $GameDir
if (-not $game) { Die "Could not find the game folder (the one with Game.exe). Copy the patch into it and run this again." }
Say "game folder : $game"

$archive = Join-Path $game "Game.rgss3a"
$stashed = Join-Path $game "Game.rgss3a.original"
$backup  = Join-Path $game "_jp_backup"
$listFile = Join-Path $here "english-patch-files.txt"

if ($Uninstall) {
    if (-not (Test-Path -LiteralPath $stashed)) { Die "Game.rgss3a.original is not there, so the patch is not installed." }
    if (Test-Path -LiteralPath $archive) { Die "Both Game.rgss3a and Game.rgss3a.original exist; resolve this by hand." }
    Rename-Item -LiteralPath $stashed "Game.rgss3a"
    if (Test-Path -LiteralPath $backup) {
        Get-ChildItem -LiteralPath $backup -Recurse -File | ForEach-Object {
            $rel = $_.FullName.Substring($backup.Length + 1)
            $dest = Join-Path $game $rel
            Copy-Item -LiteralPath $_.FullName -Destination $dest -Force
        }
        Say "restored the files saved in _jp_backup\"
    }
    Good "uninstalled - the game reads its original Japanese archive again."
    Write-Host ""
    exit 0
}

if (-not (Test-Path -LiteralPath $listFile)) { Die "english-patch-files.txt is missing next to this script." }
$patch = @{}
foreach ($line in Get-Content -LiteralPath $listFile -Encoding UTF8) {
    if ($line -match '^\s*#' -or $line.Trim() -eq "") { continue }
    $parts = $line.Split("`t")
    $patch[$parts[1].ToLowerInvariant()] = @{ Path = $parts[1]; Sha = $parts[0] }
}
Say ("patch files : " + $patch.Count)

Add-Type -TypeDefinition $rgssad -Language CSharp
$set = New-Object 'System.Collections.Generic.HashSet[string]'
foreach ($k in $patch.Keys) { [void]$set.Add($k) }

if (Test-Path -LiteralPath $archive) {
    Say "unpacking Game.rgss3a - this takes a few seconds..."
    $r = [TenkaiRgssad]::Extract($archive, $game, $set, $backup)
    Good ("unpacked {0} file(s); kept {1} patch file(s); {2} already identical" -f $r[0], $r[1], $r[3])
    if ($r[2] -gt 0) { Say ("saved {0} differing loose file(s) to _jp_backup\" -f $r[2]) }
} elseif (Test-Path -LiteralPath $stashed) {
    Warn "Game.rgss3a.original exists - the archive was already moved aside; checking the patch files only."
} else {
    Die "Neither Game.rgss3a nor Game.rgss3a.original was found. Is this the game folder?"
}

$bad = @()
foreach ($k in $patch.Keys) {
    $p = Join-Path $game ($patch[$k].Path.Replace('/', '\'))
    if (-not (Test-Path -LiteralPath $p)) { $bad += ("missing  " + $patch[$k].Path); continue }
    $h = [TenkaiRgssad]::ShaFile($p)
    if ($h -ne $patch[$k].Sha) { $bad += ("modified " + $patch[$k].Path) }
}
if ($bad.Count -gt 0) {
    Warn "some patch files are missing or differ from this release:"
    $bad | Select-Object -First 15 | ForEach-Object { Warn ("  " + $_) }
    Die "Copy ALL patch files into the game folder (replace existing) and run this again. The archive was left in place."
}

if (Test-Path -LiteralPath $archive) {
    Move-Item -LiteralPath $archive -Destination $stashed -Force
    Good "moved Game.rgss3a aside (kept as Game.rgss3a.original)"
}
Write-Host ""
Good "done - start Game.exe."
Say  "to undo: run 'Install English Patch.bat' uninstall"
Write-Host ""
