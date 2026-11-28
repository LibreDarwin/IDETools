/*
 * systemPrerequisites.m -- keep xcodebuild's DVTSystemPrerequisites link.
 *
 * Copyright (c) 2026 Sunneva N. Mariu
 * SPDX-License-Identifier: BSD-3-Clause
 */

#import "DVTSystemPrerequisites.h"

void IDEToolsSystemPrerequisitesTouch(void)
{
        (void)[DVTCacheCleaner class];
        (void)[DVTCoreDeviceDDIInstaller class];
        (void)[DVTFirstLaunchPackageInstaller class];
        (void)[DVTFirstLaunchPackageInstallerCLI class];
        (void)[DVTLicenseAgreementCLI class];
        (void)[DVTSimulatorDeviceRemover class];
        (void)[DVTSystemPrerequisitesPaths class];
}
