// SPDX-License-Identifier: MIT
// Minimal Preferences.framework declarations for this project's build.
#pragma once

#import <UIKit/UIKit.h>

@class PSListController;

@interface PSViewController : UIViewController
@property (nonatomic, weak) PSListController *rootController;
@property (nonatomic, weak) UIViewController *parentController;
- (instancetype)initForContentSize:(CGSize)size;
- (void)setRootController:(PSListController *)rootController;
- (void)setParentController:(UIViewController *)parentController;
@end
