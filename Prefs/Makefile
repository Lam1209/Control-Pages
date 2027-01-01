include $(THEOS)/makefiles/common.mk

BUNDLE_NAME = ControlPagesPrefs
ControlPagesPrefs_FILES = CPRootListController.m
ControlPagesPrefs_CFLAGS = -fobjc-arc
ControlPagesPrefs_FRAMEWORKS = UIKit Foundation
ControlPagesPrefs_PRIVATE_FRAMEWORKS = Preferences FrontBoardServices SpringBoardServices
ControlPagesPrefs_INSTALL_PATH = /Library/PreferenceBundles
ControlPagesPrefs_RESOURCE_FILES = Info.plist Root.plist $(wildcard icon*.png)

include $(THEOS_MAKE_PATH)/bundle.mk

internal-stage::
	$(ECHO_NOTHING)mkdir -p "$(THEOS_STAGING_DIR)/Library/PreferenceLoader/Preferences"$(ECHO_END)
	$(ECHO_NOTHING)cp entry.plist "$(THEOS_STAGING_DIR)/Library/PreferenceLoader/Preferences/ControlPagesPrefs.plist"$(ECHO_END)
