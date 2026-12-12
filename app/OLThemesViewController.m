// OLThemesViewController.m

#import "OLThemesViewController.h"
#import "OLEditorViewController.h"
#import "OLUI.h"
#import "OLL10n.h"
#import "OLConstants.h"
#import "OLConfiguration.h"
#import "OLNotifications.h"
#import "OLProject.h"
#import "OLProjectStore.h"
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>
#import <notify.h>

#pragma mark - Cell

@interface OLThemeCell : UICollectionViewCell
@property (nonatomic, strong) UIImageView *thumb;
@property (nonatomic, strong) UILabel *nameLabel;
@property (nonatomic, strong) UILabel *subLabel;
@property (nonatomic, strong) UIImageView *activeBadge;
- (void)configureWithProject:(OLProject *)project active:(BOOL)active;
@end

@implementation OLThemeCell

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (!self) return nil;

    self.contentView.backgroundColor = [OLUI surface];
    self.contentView.layer.cornerRadius = 16.0;
    self.contentView.layer.cornerCurve = kCACornerCurveContinuous;
    self.contentView.clipsToBounds = YES;

    _thumb = [UIImageView new];
    _thumb.contentMode = UIViewContentModeScaleAspectFill;
    _thumb.clipsToBounds = YES;
    _thumb.translatesAutoresizingMaskIntoConstraints = NO;
    _thumb.backgroundColor = [UIColor colorWithWhite:0.08 alpha:1.0];
    [self.contentView addSubview:_thumb];

    _nameLabel = [OLUI labelWithText:@"" size:14 weight:UIFontWeightSemibold];
    _nameLabel.translatesAutoresizingMaskIntoConstraints = NO;
    [self.contentView addSubview:_nameLabel];

    _subLabel = [OLUI captionLabel:@""];
    _subLabel.font = [UIFont systemFontOfSize:11 weight:UIFontWeightRegular];
    _subLabel.translatesAutoresizingMaskIntoConstraints = NO;
    [self.contentView addSubview:_subLabel];

    _activeBadge = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"checkmark.circle.fill"]];
    _activeBadge.tintColor = [UIColor colorWithRed:0.30 green:0.78 blue:0.52 alpha:1.0];
    _activeBadge.translatesAutoresizingMaskIntoConstraints = NO;
    _activeBadge.hidden = YES;
    [self.contentView addSubview:_activeBadge];

    [NSLayoutConstraint activateConstraints:@[
        [_thumb.leadingAnchor constraintEqualToAnchor:self.contentView.leadingAnchor],
        [_thumb.trailingAnchor constraintEqualToAnchor:self.contentView.trailingAnchor],
        [_thumb.topAnchor constraintEqualToAnchor:self.contentView.topAnchor],
        [_thumb.heightAnchor constraintEqualToAnchor:self.contentView.heightAnchor multiplier:0.74],

        [_nameLabel.leadingAnchor constraintEqualToAnchor:self.contentView.leadingAnchor constant:12],
        [_nameLabel.trailingAnchor constraintEqualToAnchor:self.contentView.trailingAnchor constant:-12],
        [_nameLabel.topAnchor constraintEqualToAnchor:_thumb.bottomAnchor constant:8],

        [_subLabel.leadingAnchor constraintEqualToAnchor:_nameLabel.leadingAnchor],
        [_subLabel.trailingAnchor constraintEqualToAnchor:_nameLabel.trailingAnchor],
        [_subLabel.topAnchor constraintEqualToAnchor:_nameLabel.bottomAnchor constant:2],

        [_activeBadge.trailingAnchor constraintEqualToAnchor:self.contentView.trailingAnchor constant:-10],
        [_activeBadge.topAnchor constraintEqualToAnchor:self.contentView.topAnchor constant:10],
        [_activeBadge.widthAnchor constraintEqualToConstant:20],
        [_activeBadge.heightAnchor constraintEqualToConstant:20],
    ]];
    return self;
}

- (void)configureWithProject:(OLProject *)project active:(BOOL)active {
    _nameLabel.text = project.name;
    _subLabel.text = project.displaySubtitle;
    _activeBadge.hidden = !active;

    UIImage *img = project.wallpaperPath ? [UIImage imageWithContentsOfFile:project.wallpaperPath] : nil;
    if (img) {
        _thumb.image = img;
        _thumb.contentMode = UIViewContentModeScaleAspectFill;
    } else {
        _thumb.image = [UIImage systemImageNamed:@"photo"];
        _thumb.contentMode = UIViewContentModeCenter;
        _thumb.tintColor = [OLUI textSecondary];
    }
}

@end

#pragma mark - Controller

@interface OLThemesViewController () <UICollectionViewDataSource, UICollectionViewDelegate,
                                      UIDocumentPickerDelegate>
@end

@implementation OLThemesViewController {
    UICollectionView *_collection;
    NSArray<OLProject *> *_projects;
    NSString *_activeIdentifier;
}

- (void)viewDidLoad {
    [super viewDidLoad];
    self.title = OLL(@"themes.title");
    self.view.backgroundColor = [OLUI background];

    self.navigationItem.rightBarButtonItems = @[
        [[UIBarButtonItem alloc] initWithImage:[UIImage systemImageNamed:@"plus"]
                                         style:UIBarButtonItemStylePlain
                                        target:self
                                        action:@selector(createTheme)],
        [[UIBarButtonItem alloc] initWithImage:[UIImage systemImageNamed:@"square.and.arrow.down"]
                                         style:UIBarButtonItemStylePlain
                                        target:self
                                        action:@selector(importTheme)],
    ];

    UICollectionViewFlowLayout *layout = [UICollectionViewFlowLayout new];
    layout.itemSize = CGSizeMake(160, 210);
    layout.minimumInteritemSpacing = 14;
    layout.minimumLineSpacing = 16;
    layout.sectionInset = UIEdgeInsetsMake(16, 20, 32, 20);

    _collection = [[UICollectionView alloc] initWithFrame:CGRectZero collectionViewLayout:layout];
    _collection.backgroundColor = [OLUI background];
    _collection.dataSource = self;
    _collection.delegate = self;
    _collection.translatesAutoresizingMaskIntoConstraints = NO;
    _collection.alwaysBounceVertical = YES;
    [_collection registerClass:[OLThemeCell class] forCellWithReuseIdentifier:@"cell"];
    [self.view addSubview:_collection];

    [NSLayoutConstraint activateConstraints:@[
        [_collection.leadingAnchor constraintEqualToAnchor:self.view.leadingAnchor],
        [_collection.trailingAnchor constraintEqualToAnchor:self.view.trailingAnchor],
        [_collection.topAnchor constraintEqualToAnchor:self.view.safeAreaLayoutGuide.topAnchor],
        [_collection.bottomAnchor constraintEqualToAnchor:self.view.bottomAnchor],
    ]];

    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(reload)
                                                 name:OLThemeStoreDidChangeNotification
                                               object:nil];
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)viewWillAppear:(BOOL)animated {
    [super viewWillAppear:animated];
    [self reload];
}

- (void)reload {
    _projects = [[OLProjectStore sharedStore] allProjects];
    _activeIdentifier = [[OLProjectStore sharedStore] activeProject].identifier;
    [_collection reloadData];
}

#pragma mark - Collection

- (NSInteger)collectionView:(UICollectionView *)cv numberOfItemsInSection:(NSInteger)section {
    return (NSInteger)_projects.count;
}

- (UICollectionViewCell *)collectionView:(UICollectionView *)cv
                  cellForItemAtIndexPath:(NSIndexPath *)indexPath {
    OLThemeCell *cell = [cv dequeueReusableCellWithReuseIdentifier:@"cell" forIndexPath:indexPath];
    OLProject *p = _projects[indexPath.item];
    [cell configureWithProject:p active:[p.identifier isEqualToString:_activeIdentifier]];
    return cell;
}

- (void)collectionView:(UICollectionView *)cv didSelectItemAtIndexPath:(NSIndexPath *)indexPath {
    OLProject *p = _projects[indexPath.item];
    [self presentEditorForProject:p isNew:NO];
}

- (UIContextMenuConfiguration *)collectionView:(UICollectionView *)cv
    contextMenuConfigurationForItemAtIndexPath:(NSIndexPath *)indexPath
                                         point:(CGPoint)point {
    OLProject *p = _projects[indexPath.item];
    __weak typeof(self) weakSelf = self;
    return [UIContextMenuConfiguration configurationWithIdentifier:nil
                                                   previewProvider:nil
                                                    actionProvider:^UIMenu *(NSArray<UIMenuElement *> *suggested) {
        __strong __typeof__(weakSelf) self = weakSelf;
        if (!self) return nil;

        UIAction *apply = [UIAction actionWithTitle:OLL(@"themes.apply")
                                             image:[UIImage systemImageNamed:@"checkmark"]
                                        identifier:nil
                                           handler:^(UIAction *a) { [self applyProject:p]; }];
        UIAction *rename = [UIAction actionWithTitle:OLL(@"themes.rename")
                                              image:[UIImage systemImageNamed:@"pencil"]
                                         identifier:nil
                                            handler:^(UIAction *a) { [self renameProject:p]; }];
        UIAction *dup = [UIAction actionWithTitle:OLL(@"themes.duplicate")
                                           image:[UIImage systemImageNamed:@"plus.square.on.square"]
                                      identifier:nil
                                         handler:^(UIAction *a) {
            NSError *e = nil;
            [[OLProjectStore sharedStore] duplicateProject:p error:&e];
            if (e) [self showAlert:OLL(@"common.error") message:e.localizedDescription];
            [self reload];
        }];
        UIAction *exportA = [UIAction actionWithTitle:OLL(@"themes.export")
                                                image:[UIImage systemImageNamed:@"square.and.arrow.up"]
                                           identifier:nil
                                              handler:^(UIAction *a) { [self exportProject:p]; }];
        UIAction *del = [UIAction actionWithTitle:OLL(@"themes.delete")
                                           image:[UIImage systemImageNamed:@"trash"]
                                      identifier:nil
                                         handler:^(UIAction *a) { [self confirmDelete:p]; }];
        del.attributes = UIMenuElementAttributesDestructive;

        return [UIMenu menuWithTitle:p.name
                            children:@[apply, rename, dup, exportA, del]];
    }];
}

#pragma mark - Actions

- (void)createTheme {
    OLProject *p = [[OLProjectStore sharedStore] createProjectWithName:
                    [NSString stringWithFormat:@"%@ %lu", OLL(@"home.new_theme"),
                     (unsigned long)(_projects.count + 1)]];
    [self presentEditorForProject:p isNew:YES];
}

- (void)presentEditorForProject:(OLProject *)project isNew:(BOOL)isNew {
    OLEditorViewController *editor = [[OLEditorViewController alloc] initWithProject:project isNew:isNew];
    __weak typeof(self) weakSelf = self;
    editor.onFinish = ^(BOOL applied, OLProject *result) {
        __strong __typeof__(weakSelf) self = weakSelf;
        if (!self) return;
        [self dismissViewControllerAnimated:YES completion:^{ [self reload]; }];
    };
    UINavigationController *nav = [[UINavigationController alloc] initWithRootViewController:editor];
    nav.modalPresentationStyle = UIModalPresentationFullScreen;
    nav.navigationBarHidden = YES;
    [self presentViewController:nav animated:YES completion:nil];
}

- (void)applyProject:(OLProject *)p {
    NSError *err = nil;
    if (![[OLProjectStore sharedStore] setActiveProject:p error:&err]) {
        [self showAlert:OLL(@"common.error") message:err.localizedDescription];
        return;
    }
    notify_post(OLThemeAppliedDarwinNotification.UTF8String);
    [self reload];
}

- (void)renameProject:(OLProject *)p {
    UIAlertController *a = [UIAlertController alertControllerWithTitle:OLL(@"themes.rename")
                                                              message:nil
                                                       preferredStyle:UIAlertControllerStyleAlert];
    [a addTextFieldWithConfigurationHandler:^(UITextField *tf) { tf.text = p.name; }];
    [a addAction:[UIAlertAction actionWithTitle:OLL(@"common.close") style:UIAlertActionStyleCancel handler:nil]];
    [a addAction:[UIAlertAction actionWithTitle:OLL(@"common.ok") style:UIAlertActionStyleDefault handler:^(UIAlertAction *x) {
        NSString *name = a.textFields.firstObject.text;
        if (name.length) {
            p.name = name;
            [[OLProjectStore sharedStore] saveProject:p error:nil];
            [self reload];
        }
    }]];
    [self presentViewController:a animated:YES completion:nil];
}

- (void)confirmDelete:(OLProject *)p {
    UIAlertController *a = [UIAlertController alertControllerWithTitle:OLL(@"themes.delete_confirm")
                                                              message:p.name
                                                       preferredStyle:UIAlertControllerStyleAlert];
    [a addAction:[UIAlertAction actionWithTitle:OLL(@"common.close") style:UIAlertActionStyleCancel handler:nil]];
    [a addAction:[UIAlertAction actionWithTitle:OLL(@"themes.delete") style:UIAlertActionStyleDestructive
                                       handler:^(UIAlertAction *x) {
        NSError *err = nil;
        if (![[OLProjectStore sharedStore] deleteProject:p error:&err]) {
            [self showAlert:OLL(@"common.error") message:err.localizedDescription];
        }
        [self reload];
    }]];
    [self presentViewController:a animated:YES completion:nil];
}

- (void)exportProject:(OLProject *)p {
    NSError *err = nil;
    NSData *data = [[OLProjectStore sharedStore] exportArchiveForProject:p error:&err];
    if (!data) {
        [self showAlert:OLL(@"common.error") message:err.localizedDescription];
        return;
    }
    NSString *tmp = [NSTemporaryDirectory() stringByAppendingPathComponent:
                     [NSString stringWithFormat:@"%@.originliquid", p.name]];
    [data writeToFile:tmp atomically:YES];

    UIActivityViewController *avc = [[UIActivityViewController alloc] initWithActivityItems:@[[NSURL fileURLWithPath:tmp]]
                                                                     applicationActivities:nil];
    avc.popoverPresentationController.sourceView = self.view;
    avc.popoverPresentationController.sourceRect = CGRectMake(self.view.bounds.size.width * 0.5,
                                                              self.view.bounds.size.height * 0.5, 1, 1);
    [self presentViewController:avc animated:YES completion:nil];
}

- (void)importTheme {
    UIDocumentPickerViewController *picker =
        [[UIDocumentPickerViewController alloc] initForOpeningContentTypes:@[UTTypeData]
                                                                   asCopy:YES];
    picker.delegate = (id<UIDocumentPickerDelegate>)self;
    picker.allowsMultipleSelection = NO;
    [self presentViewController:picker animated:YES completion:nil];
}

- (void)documentPicker:(UIDocumentPickerViewController *)controller
didPickDocumentsAtURLs:(NSArray<NSURL *> *)urls {
    NSURL *url = urls.firstObject;
    if (!url) return;

    NSError *err = nil;
    NSData *data = [NSData dataWithContentsOfURL:url options:0 error:&err];
    if (!data) {
        [self showAlert:OLL(@"themes.import_failed") message:err.localizedDescription];
        return;
    }
    OLProject *p = [[OLProjectStore sharedStore] importArchiveData:data error:&err];
    if (!p) {
        [self showAlert:OLL(@"themes.import_failed") message:err.localizedDescription ?: @""];
        return;
    }
    [self reload];
}

- (void)showAlert:(NSString *)title message:(NSString *)message {
    UIAlertController *a = [UIAlertController alertControllerWithTitle:title
                                                              message:message
                                                       preferredStyle:UIAlertControllerStyleAlert];
    [a addAction:[UIAlertAction actionWithTitle:OLL(@"common.ok") style:UIAlertActionStyleDefault handler:nil]];
    [self presentViewController:a animated:YES completion:nil];
}

@end
