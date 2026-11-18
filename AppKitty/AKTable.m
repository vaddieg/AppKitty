#import "AKTable.h"

@implementation AKTableDataSource
{
    NSArray<NSArray<NSString *> *> *_rows;
}

- (instancetype)initWithRows:(NSArray<NSArray<NSString *> *> *)rows {
    if ((self = [super init])) {
        _rows = [rows copy];
    }
    return self;
}

- (NSArray<NSArray<NSString *> *> *)rows { return _rows; }

#pragma mark - NSTableViewDataSource

- (NSInteger)numberOfRowsInTableView:(NSTableView *)tableView {
    return (NSInteger)_rows.count;
}

- (id)tableView:(NSTableView *)tableView
    objectValueForTableColumn:(nullable NSTableColumn *)tableColumn
                        row:(NSInteger)row {
    if (row < 0 || row >= (NSInteger)_rows.count) return @"";
    NSArray<NSString *> *r = _rows[row];
    // Cell-based tables index by column position, not identity.
    NSInteger idx = 0;
    if (tableColumn) {
        NSArray<NSTableColumn *> *cols = tableView.tableColumns;
        for (NSInteger i = 0; i < (NSInteger)cols.count; i++) {
            if (cols[i] == tableColumn) { idx = i; break; }
        }
    }
    if (idx >= (NSInteger)r.count) return @"";
    return r[idx];
}

@end
