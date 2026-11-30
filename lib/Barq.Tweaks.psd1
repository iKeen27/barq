@{
    Entries = @(
        @{ Id='GameMode'; Category='Competitive'; Tier='Direct'; Label='GameMode'; State='GameMode'; Apply='GameModeApply'; Undo='GameModeRestore'; Target='GameModeOn'; Scope='TweakAccount'; Warning='GameModeConfirmOn'; Restart='TweakRestartNone' }
        @{ Id='BackgroundRecording'; Category='Competitive'; Tier='Direct'; Label='BackgroundRecording'; State='BackgroundRecording'; Apply='DisableRecording'; Undo='RestoreRecording'; Target='Off'; Scope='TweakAccount'; Warning='RecordingConfirmDisable'; Restart='TweakRestartNone' }
        @{ Id='XboxStartup'; Category='Advanced'; Tier='Direct'; Label='XboxStartup'; State='XboxStartup'; Apply='DisableXboxStartup'; Undo='RestoreXboxStartup'; Target='Off'; Scope='TweakAccount'; Warning='XboxStartupConfirmDisable'; Restart='TweakRestartNone' }
        @{ Id='FortniteGraphics'; Category='Competitive'; Tier='Direct'; Label='FortniteGraphics'; State='FortniteGraphics'; Apply='ApplyGraphics'; Undo='RestoreGraphics'; Target='GraphicsHighPerformance'; Scope='TweakAccount'; Warning='GraphicsConfirmApply'; Restart='TweakRestartGame' }
        @{ Id='Hags'; Category='Advanced'; Tier='Guided'; Label='Hags'; State='Hags'; Apply='OpenHagsSettings'; Undo='OpenHagsSettings'; Target='Hags'; Scope='TweakDevice'; Warning='Hags'; Restart='TweakRestartWindows' }
        @{ Id='PowerPlans'; Category='Advanced'; Tier='Direct'; Label='PowerPlans'; State='PowerPlans'; Apply='ApplyBalanced'; Undo='RestorePowerPlan'; Target='PowerPlans'; Scope='TweakDevice'; Warning='PowerPlanConfirm'; Restart='TweakRestartNone' }
    )
}
