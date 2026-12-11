// OLL10n.h
// Two-language table (ru / en). Kept in-binary so the app bundle has no
// resource-path dependencies inside a rootless jailbreak.
//
// Usage: OLL(@"home.new_theme")  ->  "Новая тема" / "New Theme"

#import <Foundation/Foundation.h>

NSString *OLL(NSString *key);

// YES when the preferred language is Russian.
BOOL OLUsesRussian(void);
