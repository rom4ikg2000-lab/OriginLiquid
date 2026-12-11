// OLProjectStore.h
// Theme library: create/save/delete/duplicate/export/import.

#import <Foundation/Foundation.h>
#import "OLProject.h"

NS_ASSUME_NONNULL_BEGIN

typedef void (^OLProjectStoreCompletion)(BOOL success, NSError *_Nullable error);

@interface OLProjectStore : NSObject

+ (instancetype)sharedStore;

- (NSArray<OLProject *> *)allProjects;          // newest updated first
- (nullable OLProject *)projectWithIdentifier:(NSString *)identifier;

- (OLProject *)createProjectWithName:(NSString *)name;
- (BOOL)saveProject:(OLProject *)project error:(NSError **)error;
- (BOOL)deleteProject:(OLProject *)project error:(NSError **)error;
- (nullable OLProject *)duplicateProject:(OLProject *)project error:(NSError **)error;

// Currently applied theme (used by SpringBoard).
- (nullable OLProject *)activeProject;
- (BOOL)setActiveProject:(nullable OLProject *)project error:(NSError **)error;

// .originliquid container (ZIP).
- (nullable NSData *)exportArchiveForProject:(OLProject *)project error:(NSError **)error;
- (nullable OLProject *)importArchiveData:(NSData *)data error:(NSError **)error;

- (NSString *)directoryForProject:(OLProject *)project;

@end

NS_ASSUME_NONNULL_END
