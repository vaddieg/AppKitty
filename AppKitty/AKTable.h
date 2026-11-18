#import <Cocoa/Cocoa.h>

NS_ASSUME_NONNULL_BEGIN

/// Data source that feeds an NSTableView from rows captured out of an HTML
/// <table> (static mode). Used when the table has no `data-datasource`
/// binding; the owner then never sees the data source and can still call
/// -reloadData on the table freely.
@interface AKTableDataSource : NSObject <NSTableViewDataSource>

/// Row-major cell values (strings), captured from <tr>/<td> content.
@property (readonly, copy) NSArray<NSArray<NSString *> *> *rows;

- (instancetype)initWithRows:(NSArray<NSArray<NSString *> *> *)rows;

@end

NS_ASSUME_NONNULL_END
