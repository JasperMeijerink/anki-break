# Anki-Break helper for Windows, called by anki-break.sh through powershell.exe.
# Works with Windows PowerShell 5.1, which every Windows 10 and 11 has.
#
#   win.ps1 find-anki            path of anki.exe, or nothing
#   win.ps1 front                "anki <window>", "claude <window>" or "other <program>"
#   win.ps1 anki-window          "<window> <pid>" of the Anki main window, or nothing
#   win.ps1 idle-ms              milliseconds since the last keyboard or mouse input
#   win.ps1 wait-idle <ms> <s>   exit 0 once idle for <ms>, exit 1 after <s> seconds
#   win.ps1 launch <path>        start Anki
#   win.ps1 focus <window>       bring that window to the front
#   win.ps1 focus-anki           bring the Anki main window to the front
#   win.ps1 quit <pid>           close the main window of that process
#
# It never reads the Anki collection and makes no network connections.

param(
    [string]$Command = '',
    [string]$Arg1 = '',
    [string]$Arg2 = ''
)

$ErrorActionPreference = 'Stop'

function Add-WindowApi {
    Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;

public static class AnkiBreakWindow {
    [StructLayout(LayoutKind.Sequential)]
    struct LastInputInfo { public uint Size; public uint Time; }

    [DllImport("user32.dll")] static extern bool GetLastInputInfo(ref LastInputInfo info);
    [DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
    [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr window, out uint pid);
    [DllImport("user32.dll")] static extern bool SetForegroundWindow(IntPtr window);
    [DllImport("user32.dll")] static extern bool BringWindowToTop(IntPtr window);
    [DllImport("user32.dll")] static extern bool ShowWindow(IntPtr window, int command);
    [DllImport("user32.dll")] static extern bool IsWindow(IntPtr window);
    [DllImport("user32.dll")] static extern bool IsIconic(IntPtr window);
    [DllImport("user32.dll")] static extern bool AttachThreadInput(uint from, uint to, bool attach);
    [DllImport("user32.dll")] static extern void mouse_event(uint flags, int x, int y, uint data, UIntPtr extra);
    [DllImport("kernel32.dll")] static extern uint GetCurrentThreadId();

    public static uint IdleMs() {
        LastInputInfo info = new LastInputInfo();
        info.Size = (uint)Marshal.SizeOf(info);
        if (!GetLastInputInfo(ref info)) return 0;
        return unchecked((uint)Environment.TickCount - info.Time);
    }

    public static uint WindowPid(IntPtr window) {
        uint pid;
        GetWindowThreadProcessId(window, out pid);
        return pid;
    }

    // Windows only lets the program the user last used change the front
    // window. Joining the input of the window in front lifts that limit.
    // A mouse event of zero distance, which counts as input from this
    // program, is the fallback. No key is pressed, so no keystroke can grade
    // a card or open a menu.
    public static bool Activate(IntPtr window) {
        if (!IsWindow(window)) return false;
        if (IsIconic(window)) ShowWindow(window, 9);
        IntPtr front = GetForegroundWindow();
        if (front == window) return true;
        uint ignored;
        uint frontThread = GetWindowThreadProcessId(front, out ignored);
        uint me = GetCurrentThreadId();
        bool joined = frontThread != 0 && frontThread != me && AttachThreadInput(me, frontThread, true);
        BringWindowToTop(window);
        SetForegroundWindow(window);
        if (joined) AttachThreadInput(me, frontThread, false);
        if (GetForegroundWindow() == window) return true;
        mouse_event(0x0001, 0, 0, 0, UIntPtr.Zero);
        SetForegroundWindow(window);
        return GetForegroundWindow() == window;
    }
}
'@
}

# Where the Anki installers put Anki: per user since the 25.07 launcher,
# Program Files before that.
function Get-AnkiFolderList {
    $folders = @()
    if ($env:LOCALAPPDATA) { $folders += Join-Path $env:LOCALAPPDATA 'Programs\Anki' }
    if ($env:ProgramFiles) { $folders += Join-Path $env:ProgramFiles 'Anki' }
    if (${env:ProgramFiles(x86)}) { $folders += Join-Path ${env:ProgramFiles(x86)} 'Anki' }
    return $folders
}

function Find-Anki {
    foreach ($folder in Get-AnkiFolderList) {
        $exe = Join-Path $folder 'anki.exe'
        if (Test-Path -LiteralPath $exe) { return $exe }
    }
    $keys = @(
        'HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\*',
        'HKLM:\Software\Microsoft\Windows\CurrentVersion\Uninstall\*',
        'HKLM:\Software\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*'
    )
    foreach ($key in $keys) {
        $entries = Get-ItemProperty -Path $key -ErrorAction SilentlyContinue |
            Where-Object { $_.PSObject.Properties['DisplayName'] -and $_.DisplayName -like 'Anki*' -and $_.PSObject.Properties['InstallLocation'] -and $_.InstallLocation }
        foreach ($entry in $entries) {
            $exe = Join-Path $entry.InstallLocation 'anki.exe'
            if (Test-Path -LiteralPath $exe) { return $exe }
        }
    }
    return $null
}

# Anki runs as anki.exe, or in the launcher builds as Python with a main
# window titled "<profile> - Anki".
function Test-AnkiProcess($process) {
    $name = $process.ProcessName.ToLowerInvariant()
    if ($name -eq 'anki') { return $true }
    if (($name -eq 'python' -or $name -eq 'pythonw') -and $process.MainWindowTitle -match '(^| - )Anki$') { return $true }
    return $false
}

function Get-AnkiWindow {
    foreach ($process in Get-Process) {
        if ($process.MainWindowHandle -ne [IntPtr]::Zero -and (Test-AnkiProcess $process)) {
            return $process
        }
    }
    return $null
}

function Test-ClaudeProcess($entry) {
    $name = ([string]$entry.Name).ToLowerInvariant()
    if ($name -eq 'claude.exe') { return $true }
    if ($name -eq 'node.exe' -and ([string]$entry.CommandLine) -match 'claude-code') { return $true }
    return $false
}

# True when the program that owns the front window runs Claude Code: a
# terminal, an editor or the Claude desktop app with Claude Code among its
# child processes. A terminal that Windows handed a console to (the default
# terminal setting) does not own the shell it shows, so for a terminal any
# running Claude Code counts.
function Test-ClaudeHost([int]$rootPid) {
    $entries = Get-CimInstance -ClassName Win32_Process -Property ProcessId, ParentProcessId, Name, CommandLine
    $byPid = @{}
    $children = @{}
    foreach ($entry in $entries) {
        $id = [int]$entry.ProcessId
        $parent = [int]$entry.ParentProcessId
        $byPid[$id] = $entry
        if (-not $children.ContainsKey($parent)) { $children[$parent] = New-Object System.Collections.ArrayList }
        [void]$children[$parent].Add($entry)
    }
    $root = $byPid[$rootPid]
    $terminal = $false
    if ($root) {
        $rootName = ([string]$root.Name).ToLowerInvariant()
        $terminal = $rootName -eq 'windowsterminal.exe' -or $rootName -eq 'conhost.exe' -or $rootName -eq 'openconsole.exe'
        if ($rootName -eq 'conhost.exe' -or $rootName -eq 'openconsole.exe') { $rootPid = [int]$root.ParentProcessId }
    }
    $queue = New-Object System.Collections.Queue
    $queue.Enqueue($rootPid)
    $seen = @{}
    while ($queue.Count -gt 0) {
        $id = [int]$queue.Dequeue()
        if ($seen.ContainsKey($id)) { continue }
        $seen[$id] = $true
        if (-not $children.ContainsKey($id)) { continue }
        foreach ($child in $children[$id]) {
            if (Test-ClaudeProcess $child) { return $true }
            $queue.Enqueue([int]$child.ProcessId)
        }
    }
    if ($terminal) {
        foreach ($entry in $entries) {
            if (Test-ClaudeProcess $entry) { return $true }
        }
    }
    return $false
}

function Get-FrontWindow {
    Add-WindowApi
    $window = [AnkiBreakWindow]::GetForegroundWindow()
    if ($window -eq [IntPtr]::Zero) { return }
    $frontPid = [int][AnkiBreakWindow]::WindowPid($window)
    $process = Get-Process -Id $frontPid -ErrorAction SilentlyContinue
    if (-not $process) { return }
    if (Test-AnkiProcess $process) {
        Write-Output "anki $($window.ToInt64())"
    } elseif (Test-ClaudeHost $frontPid) {
        Write-Output "claude $($window.ToInt64())"
    } else {
        Write-Output "other $($process.ProcessName)"
    }
}

function Test-Number([string]$value) {
    return $value -match '^[0-9]{1,20}$'
}

try {
    switch ($Command) {
        'find-anki' {
            $exe = Find-Anki
            if ($exe) { Write-Output $exe }
        }
        'front' {
            Get-FrontWindow
        }
        'anki-window' {
            $process = Get-AnkiWindow
            if ($process) { Write-Output "$($process.MainWindowHandle.ToInt64()) $($process.Id)" }
        }
        'idle-ms' {
            Add-WindowApi
            Write-Output ([AnkiBreakWindow]::IdleMs())
        }
        'wait-idle' {
            if (-not (Test-Number $Arg1) -or -not (Test-Number $Arg2)) { exit 2 }
            Add-WindowApi
            $waited = 0
            while ([AnkiBreakWindow]::IdleMs() -lt [uint32]$Arg1) {
                if ($waited -ge [int]$Arg2) { exit 1 }
                Start-Sleep -Seconds 1
                $waited++
            }
        }
        'launch' {
            if (-not $Arg1 -or -not (Test-Path -LiteralPath $Arg1)) { exit 2 }
            Start-Process -FilePath $Arg1 | Out-Null
        }
        'focus' {
            if (-not (Test-Number $Arg1)) { exit 2 }
            Add-WindowApi
            if (-not [AnkiBreakWindow]::Activate([IntPtr][int64]$Arg1)) { exit 1 }
        }
        'focus-anki' {
            $process = Get-AnkiWindow
            if (-not $process) { exit 1 }
            Add-WindowApi
            if (-not [AnkiBreakWindow]::Activate($process.MainWindowHandle)) { exit 1 }
        }
        'quit' {
            if (-not (Test-Number $Arg1)) { exit 2 }
            $process = Get-Process -Id ([int]$Arg1) -ErrorAction SilentlyContinue
            if (-not $process -or -not $process.CloseMainWindow()) { exit 1 }
        }
        default {
            [Console]::Error.WriteLine('usage: win.ps1 find-anki|front|anki-window|idle-ms|wait-idle|launch|focus|focus-anki|quit')
            exit 2
        }
    }
} catch {
    [Console]::Error.WriteLine($_.Exception.Message)
    exit 1
}
exit 0
