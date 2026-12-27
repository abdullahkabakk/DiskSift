#pragma once
#import "policy.h"

#define DS_PAGE_SIZE 25
void initUI(void);
void setSelectedItem(NSUInteger index);
void showListing(NSString *path, Listing *listing, size_t page, int all);
void showFilteredListing(NSString *path, Listing *listing, NSIndexSet *indices, size_t page);
void showInfo(NSString *path, Entry *entry);
void help(void);
