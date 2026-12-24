// SPDX-License-Identifier: MIT
// Minimal Preferences.framework declarations for this project's build.
#pragma once

#import <UIKit/UIKit.h>
#import <Preferences/PSSpecifier.h>

@interface PSTableCell : UITableViewCell
@property (nonatomic, readonly) PSSpecifier *specifier;
+ (PSCellType)cellTypeFromString:(NSString *)string;
@end
