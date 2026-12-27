#pragma once
#import "policy.h"

#define DS_PAGE_SIZE 25
void initUI(void);
void showListing(NSString *path, Listing *listing, size_t page, int all);
void showInfo(NSString *path, Entry *entry);
void help(void);
