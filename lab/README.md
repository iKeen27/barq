# Phase 02 startup recovery lab

## Smart Cleanup fixture suite

Generate the test configuration from the repository root with
`powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\lab\New-CleanupSandboxLab.ps1`.
Open the returned WSB and read `Results\smart-cleanup.json` beside it. The suite uses
a fresh Temp fixture inside the guest. It exercises individual approval, locks,
file identity, hard links, a substituted junction, path escape, a stale preview,
empty and repeated operations, and distinct logical and observed disk changes.

## Startup recovery lab

This lab qualifies a single artificial Startup entry. Run the live steps in a disposable Windows Sandbox environment on a build that persists guest data across restarts. The lab refuses registry mode unless the Windows account is the Sandbox test account. A normal Measure build excludes the lab.

## Fixture verification

From the repository root, run the following command in the current user's context.

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\lab\Verify-StartupRecovery.ps1
```

The fixture replaces the Run entry with a JSON file in a unique verification directory. It checks the exact value and type, stale preview, interruption after durable backup or after changing the target, conflict on restore, and recovery from a durable copy after moving the extracted folder. This verifies the lab logic against files. Registry behavior and restart behavior require the guest.

## Guest verification

To automate the Registry checks and two in-guest reboots, generate a disposable Sandbox configuration from the repository root.

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\lab\New-StartupSandboxLab.ps1
```

Open the returned `.wsb` file. It maps only the lab scripts as read-only input and a new writable results directory. Networking and clipboard redirection are disabled. The guest exercises both simulated interruptions and checks that conflicting Registry values are preserved. It records pre-reboot evidence in `before-restart.json` and verifies restoration from the durable copy in `after-restart.json`. After the second reboot, the restored Run entry writes `after-restored-sign-in.json`. Check that the three boot timestamps differ. A guest failure is saved in a separate stage-specific JSON file.

### Manual verification

Copy `StartupRecovery.ps1` and `Write-StartupMarker.ps1` to a writable folder in a fresh guest. Keep the host input mappings read-only. Use Windows PowerShell 5.1 inside the guest.

```powershell
.\StartupRecovery.ps1 Seed
.\StartupRecovery.ps1 Preview
Copy-Item -LiteralPath .\Write-StartupMarker.ps1 -Destination (Join-Path $env:LOCALAPPDATA 'Barq\Phase02Lab\Recovery\Write-StartupMarker.ps1')
.\StartupRecovery.ps1 Apply
.\StartupRecovery.ps1 Status
```

Expect `Absent` with a valid backup. Rename the extracted folder inside the guest. Restart **inside the guest** without closing Windows Sandbox. On the next sign-in, run the independent copy from its durable user location.

```powershell
$script = Join-Path $env:LOCALAPPDATA 'Barq\Phase02Lab\Recovery\StartupRecovery.ps1'
& $script Status
& $script Restore
& $script Status
```

Verify the first status is `Absent` and the marker is absent. After restore verify `Expected`. Restart the guest once more and verify that the marker file appears following sign-in. Allow time for Windows to launch Run entries. Keep observations of the actual Windows edition, build, and desktop behavior alongside this guest test. The Windows Sandbox gate does not itself qualify Windows Home or Pro on customer devices. Cleanup and real Startup targets require subsequent qualification.

- The registry primitive is adapted from historical Barq-Maintenance's user Run support. The lab rechecks the raw value and kind before removal and saves a standalone recovery copy outside the extracted folder before mutation.
- [Windows Sandbox configuration](https://learn.microsoft.com/windows/security/application-security/application-isolation/windows-sandbox/windows-sandbox-configure-using-wsb-file), [guest restart behavior](https://learn.microsoft.com/en-us/windows/security/threat-protection/windows-sandbox/windows-sandbox-overview), and [Run/RunOnce behavior](https://learn.microsoft.com/en-us/windows/win32/setupapi/run-and-runonce-registry-keys).

## Real application startup rehearsal

The Everything rehearsal uses the verified English x64 portable executable from the
[voidtools download page](https://www.voidtools.com/downloads/). The release under test
is `1.5.0.1424b`. Confirm the vendor archive digest and a valid voidtools Authenticode
signature before creating the guest. The generator also checks the exact executable
digest.

```powershell
.\lab\New-StartupSandboxLab.ps1 -EverythingExecutable 'C:\LabInputs\Everything.exe'
```

Open the generated `.wsb` and review its `Results` directory. The rehearsal uses
Everything's documented current-user startup option to create one HKCU Run entry,
then checks eligibility, preserves a changed target, applies an explicit one-entry
approval, and restores the exact command and registry type after reboot. It observes
the restored process after a second reboot. The recovery copy and DPAPI-protected
original record live under the guest's local user profile outside the extracted
Barq folder. The executable is a lab dependency and stays outside distributable Barq.

Use the vendor's **Start Everything on system startup** option for ordinary app
configuration. The experiment does not qualify Apply on a customer edition or
build. Task and service changes remain report-only in Barq.

- [Current-user startup option](https://www.voidtools.com/support/everything/command_line_options/#installation)
  and [vendor notes on per-user startup support](https://www.voidtools.com/forum/viewtopic.php?t=16868).

## Windows 11 Home or Pro qualification

Run `New-BarqQualificationVm.ps1` with administrative privileges to provision the named,
disconnected Generation 2 VM. For the pinned English x64 installation image,
`Set-BarqQualificationVmMedia.ps1` verifies and attaches the ISO. Install the licensed
target edition in the guest and finish initial sign-in. Record the exact edition,
build and revision. Prepare a local guest kit with
`New-BarqHyperVGuestKit.ps1 -EverythingExecutable <verified path>`.

If the DVD boot fails on the new VM, `Deploy-BarqQualificationGuest.ps1` can
apply the verified Windows 11 Pro image to the blank lab VHD and write its UEFI
boot files. The script checks the VM, the exact VHD or its direct automatic
checkpoint, and the mounted disk identity before partitioning. It copies the
guest kit to `C:\BarqQualification` inside the guest before first boot.

Transfer and extract the kit inside the disposable guest. Disconnect the guest
network and start the rehearsal as its dedicated test user. The lab restarts the
guest twice. Sign in as the same test user after each restart.

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\Invoke-EverythingStartupLab.ps1 -HyperVGuest
```

Evidence is stored under `%LOCALAPPDATA%\Barq\StartupAppLab\Results` in the guest.
The guest mode checks the architecture, Hyper-V virtual hardware, Windows build
and edition before it permits a change. Device qualification requires actual
evidence on the exact target build. The public package continues to expose the
read-only Startup report.

- [Windows 11 virtual machine requirements](https://learn.microsoft.com/en-us/windows/whats-new/windows-11-requirements#virtual-machine-support).

## Startup lab package

Build the separate lab ZIP with `.\Build-Barq.ps1 -StartupLab`. Extract it
into the offline Windows 11 Pro x64 build 26300 Hyper-V guest after running the
Everything rehearsal. Run `Start-Barq.cmd` and open **Startup lab**.

After **Review startup**, the lab build can also show **Review Everything startup**.
The shortcut appears when the current-user Run entry matches the qualified
Everything executable. The lab rechecks that entry before preview and apply.

1. Select **Preview disable** and then **Apply disable**. Check that the window verifies
   removal of the current user's Everything Run entry.
2. Select the saved recovery record and use **Restore entry** to verify restoration.
   For the independent recovery check, repeat **Preview disable** and **Apply disable**.
   Copy the command for the new record, close Barq, move the extracted folder,
   and run the command from the same Windows account.
3. To check a stale preview in the disposable guest, preview with the approved
   entry present, change the test entry through the vendor setting, then apply
   the existing preview. Check **Changed since preview** and put the test setting
   back before another run.

### Interruption with a real Run entry

In the same offline guest, place `Verify-EverythingInterruption.ps1` and
`CleanupGuestGuard.ps1` beside `EverythingStartupControl.ps1` in `lab`. Run
`powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\lab\Verify-EverythingInterruption.ps1`
while the qualified Everything Run entry is present. A dedicated PowerShell
worker exits at each of two controlled interruption points. The harness moves
the worker folder before calling the unmodified recovery copy, then compares
the restored registry value and type. Results are stored under
`%LOCALAPPDATA%\Barq\StartupAppLab\Results\Interruption-*`.
