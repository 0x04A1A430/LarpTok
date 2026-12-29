#import "PhotoSave.h"
#import "../Runtime.h"
#import "Filenames.h"
#import <Photos/Photos.h>

void LTSaveToPhotos(NSArray<NSURL *> *files, BOOL video, BOOL keepNames,
                    void (^completion)(NSString *failure)) {
    id purpose = [NSBundle.mainBundle objectForInfoDictionaryKey:@"NSPhotoLibraryAddUsageDescription"];
    if (![purpose isKindOfClass:NSString.class] || ![purpose length]) {
        completion(LTTitle(@"В приложении нет описания доступа к «Фото».", @"Missing Photos usage description."));
        return;
    }
    [PHPhotoLibrary requestAuthorizationForAccessLevel:PHAccessLevelAddOnly handler:^(PHAuthorizationStatus status) {
        if (status != PHAuthorizationStatusAuthorized && status != PHAuthorizationStatusLimited) {
            dispatch_async(dispatch_get_main_queue(), ^{
                completion(LTTitle(@"Нет разрешения на добавление в «Фото».", @"Adding to Photos is not allowed."));
            });
            return;
        }
        // Keep the source files until the entire transaction completes, including on failure.
        [PHPhotoLibrary.sharedPhotoLibrary performChanges:^{
            PHAssetResourceType type = video ? PHAssetResourceTypeVideo : PHAssetResourceTypePhoto;
            for (NSUInteger i = 0; i < files.count; i++) {
                NSURL *file = files[i];
                PHAssetResourceCreationOptions *options = [PHAssetResourceCreationOptions new];
                options.originalFilename = keepNames ? file.lastPathComponent :
                    LTExportName(@"LarpTok", i, files.count, file.pathExtension);
                [[PHAssetCreationRequest creationRequestForAsset] addResourceWithType:type fileURL:file options:options];
            }
        } completionHandler:^(BOOL success, NSError *error) {
            dispatch_async(dispatch_get_main_queue(), ^{
                completion(success ? nil : (error.localizedDescription ?:
                    LTTitle(@"Не удалось сохранить в «Фото».", @"Could not save to Photos.")));
            });
        }];
    }];
}
