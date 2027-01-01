/*
 *  CPTextAttachment.j
 *  AppKit
 *
 *  Created by David Richardson on 25/10/2026.
 *  Copyright David Richardson 2026.
 *
 * This library is free software; you can redistribute it and/or
 * modify it under the terms of the GNU Lesser General Public
 * License as published by the Free Software Foundation; either
 * version 2.1 of the License, or (at your option) any later version.
 *
 * This library is distributed in the hope that it will be useful,
 * but WITHOUT ANY WARRANTY; without even the implied warranty of
 * MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE. See the GNU
 * Lesser General Public License for more details.
 *
 * You should have received a copy of the GNU Lesser General Public
 * License along with this library; if not, write to the Free Software
 * Foundation, Inc., 51 Franklin Street, Fifth Floor, Boston, MA 02110-1301 USA
 */

@import <Foundation/CPObject.j>
@import <Foundation/CPData.j>
@import <Foundation/CPItemProvider.j>
@import <Foundation/CPNotificationCenter.j>

@import "CGGeometry.j"
@import "CPImage.j"
@import "CPImageView.j"

@class CPTextContainer

/*
    Posted when an attachment's displayed size changes, for example when its image has loaded.
    A text view that contains the attachment lays its text out again.
*/
_CPTextAttachmentDidChangeSizeNotification = @"_CPTextAttachmentDidChangeSizeNotification";

/*!
    @ingroup appkit
    @class CPTextAttachment

    A CPTextAttachment holds an image in rich text, as NSTextAttachment does in Cocoa. The text
    holds the attachment as one attachment character (CPAttachmentCharacter), whose
    CPAttachmentAttributeName attribute is the attachment. The attachment is edited, copied and
    undone as that one character.

    The attachment keeps the image's data and type, and shows the image in a view. As in TextKit
    2, an attachment is drawn by a view, not by a cell. The text system lays the view out as the
    character. Its place and its size are those of the attachment's bounds. Without bounds, it stands
    on the baseline with the image's natural size.
*/
@implementation CPTextAttachment : CPObject
{
    CPData          _contents;
    CPString        _fileType;
    CPImage         _image;
    CGRect          _bounds;

    CPImageView     _imageView;
}

/*!
    Initialises an attachment with image data.
    @param contentData the image's data
    @param aType the image's type, as a MIME type such as \c @"image/png", or a uniform type
    identifier such as \c @"public.png"
*/
- (id)initWithData:(CPData)contentData ofType:(CPString)aType
{
    if (self = [super init])
    {
        _contents = contentData;
        _fileType = aType;
        _bounds = CGRectMakeZero();
    }

    return self;
}

- (id)init
{
    return [self initWithData:nil ofType:nil];
}

/* @ignore
    Returns an attachment made from a data URL, such as the browser's FileReader produces.
*/
+ (CPTextAttachment)_attachmentWithDataURL:(CPString)aDataURL
{
    var match = /^data:([^;,]+)(;base64)?,(.*)$/.exec(aDataURL || "");

    if (!match)
        return nil;

    var data = match[2] ? [CPData dataWithBase64:match[3]] : [CPData dataWithRawString:decodeURIComponent(match[3])];

    return [[self alloc] initWithData:data ofType:match[1]];
}

/* @ignore
    Loads the images among some items, such as chosen files, and makes an attachment from each of them. An image that
    cannot be loaded is reported in the console and left out.

    The completion handler is called once, when the last image has loaded, with the attachments in the order of the
    items. An item provider ends a load inside a run loop pass. So if the handler changes a text, its undo group is
    closed and the change is displayed, as after an event.
    @param someItemProviders the items. Those that are not images are left out.
    @param aCompletionHandler a function that takes an array of attachments, which can be empty
*/
+ (void)_loadTextAttachmentsFromItemProviders:(CPArray)someItemProviders completionHandler:(Function /*(CPArray attachments)*/)aCompletionHandler
{
    var images = someItemProviders.filter(function(anItemProvider)
        {
            return [anItemProvider hasItemConformingToTypeIdentifier:@"image/*"];
        }),
        attachments = [],
        remainingCount = images.length;

    if (!remainingCount)
        aCompletionHandler(attachments);

    images.forEach(function(anItemProvider, anIndex)
    {
        var typeIdentifier = [anItemProvider _registeredTypeIdentifierConformingToTypeIdentifier:@"image/*"];

        [anItemProvider loadDataRepresentationForTypeIdentifier:typeIdentifier completionHandler:function(someData, anError)
        {
            if (someData)
                attachments[anIndex] = [[self alloc] initWithData:someData ofType:typeIdentifier];
            else
                CPLog.warn("CPTextAttachment: the image " + [anItemProvider suggestedName] + " could not be loaded. " + [anError localizedDescription]);

            remainingCount--;

            // The array has a gap for each image that could not be loaded.
            if (!remainingCount)
                aCompletionHandler(attachments.filter(function(anAttachment) { return !!anAttachment; }));
        }];
    });
}

/*!
    Returns the image's data.
*/
- (CPData)contents
{
    return _contents;
}

/*!
    Sets the image's data. The image is made again from the data.
*/
- (void)setContents:(CPData)contentData
{
    _contents = contentData;
    [self _setImage:nil];
}

/*!
    Returns the image's type.
*/
- (CPString)fileType
{
    return _fileType;
}

/*!
    Sets the image's type.
*/
- (void)setFileType:(CPString)aType
{
    _fileType = aType;
}

/*!
    Returns the image. It is made from the attachment's data the first time it is needed.
*/
- (CPImage)image
{
    if (!_image && _contents)
        [self _setImage:[[CPImage alloc] initWithContentsOfFile:[self _dataURL]]];

    return _image;
}

/*!
    Sets the image. An image set this way has no data of its own unless it was made from a data
    URL, so an attachment that must be archived or copied should be made with
    -initWithData:ofType:.
*/
- (void)setImage:(CPImage)anImage
{
    [self _setImage:anImage];
}

/*!
    Returns the attachment's bounds in the text. With a zero size, the attachment takes the
    image's natural size.
*/
- (CGRect)bounds
{
    return CGRectMakeCopy(_bounds);
}

/*!
    Sets the attachment's bounds in the text.
*/
- (void)setBounds:(CGRect)aRect
{
    _bounds = CGRectMakeCopy(aRect);
    [self _updateViewSize];
}

/*!
    Returns the rectangle that the attachment occupies in its line. The typesetter sends this message when it lays the
    attachment out. This class returns the attachment's bounds or, if they are empty, a rectangle with the image's
    natural size. A subclass can override the method to fit the attachment to its line.
    @param aTextContainer the text container
    @param aRect the rectangle of the line, as far as it is known: it is as wide as the text container, and has room
    for the font of the attachment character
    @param aPoint the point on the baseline where the attachment stands, relative to the origin of this rectangle
    @param anIndex the index of the attachment character
    @return the rectangle. Its origin is relative to the point, and its y axis points up.
*/
- (CGRect)attachmentBoundsForTextContainer:(CPTextContainer)aTextContainer
                      proposedLineFragment:(CGRect)aRect
                             glyphPosition:(CGPoint)aPoint
                            characterIndex:(unsigned)anIndex
{
    return [self _displayBounds];
}

// MARK: Display

/* @ignore
    Returns the view that shows the attachment in the text. The text system lays it out as the
    attachment character.
*/
- (CPView)_attachmentView
{
    if (!_imageView)
    {
        _imageView = [[CPImageView alloc] initWithFrame:CGRectMakeZero()];
        [_imageView setImageScaling:CPImageScaleAxesIndependently];
        [_imageView setImage:[self image]];
        [self _updateViewSize];
    }

    return _imageView;
}

/*
    Returns the attachment's bounds; empty bounds fall back to the image's
    natural size, which is zero without a loaded image.
*/
- (CGRect)_displayBounds
{
    if (!CGRectIsEmpty(_bounds))
        return [self bounds];

    var image = [self image];

    if (!image || [image loadStatus] !== CPImageLoadStatusCompleted)
        return CGRectMakeZero();

    var size = [image size];

    return CGRectMake(0.0, 0.0, size.width, size.height);
}

/*
    Resizes the view to the display bounds and reports whether its size changed.
*/
- (BOOL)_updateViewSize
{
    if (!_imageView)
        return NO;

    var size = [self _displayBounds].size;

    if (CGSizeEqualToSize(size, [_imageView frameSize]))
        return NO;

    [_imageView setFrameSize:size];

    return YES;
}

/* @ignore
    Sets the image, and waits for it to load when it has not yet loaded.
*/
- (void)_setImage:(CPImage)anImage
{
    if (_image)
        [[CPNotificationCenter defaultCenter] removeObserver:self name:CPImageDidLoadNotification object:_image];

    _image = anImage;

    if (_image && [_image loadStatus] !== CPImageLoadStatusCompleted)
    {
        [[CPNotificationCenter defaultCenter] addObserver:self selector:@selector(_imageDidLoad:) name:CPImageDidLoadNotification object:_image];
        [_image load];
    }

    if (_imageView)
    {
        [_imageView setImage:_image];

        if ([self _updateViewSize])
            [[CPNotificationCenter defaultCenter] postNotificationName:_CPTextAttachmentDidChangeSizeNotification object:self];
    }
}

/* @ignore
    The image's natural size is known once it has loaded, so the view takes its size, and the
    text that contains the attachment is laid out again.
*/
- (void)_imageDidLoad:(CPNotification)aNotification
{
    /*
        A dynamic image posts the notification when any of its resolved images loads. The
        attachment took every notification as the load of its own image, so it took the size of
        an image that was still loading and stopped waiting for it.
    */
    if ([_image loadStatus] !== CPImageLoadStatusCompleted)
        return;

    [[CPNotificationCenter defaultCenter] removeObserver:self name:CPImageDidLoadNotification object:_image];

    if (_imageView)
        [_imageView setImage:_image];

    if ([self _updateViewSize])
        [[CPNotificationCenter defaultCenter] postNotificationName:_CPTextAttachmentDidChangeSizeNotification object:self];
}

/* @ignore
    Returns the attachment's data as a data URL, which the browser loads as an image.
*/
- (CPString)_dataURL
{
    return "data:" + [self _MIMEType] + ";base64," + [_contents base64];
}

/* @ignore
    Returns the image's MIME type. A uniform type identifier is mapped to its MIME type.
*/
- (CPString)_MIMEType
{
    var type = _fileType || @"image/png";

    if (type.indexOf("/") !== -1)
        return type;

    switch (type)
    {
        case @"public.jpeg":
            return @"image/jpeg";

        case @"com.compuserve.gif":
            return @"image/gif";

        case @"public.svg-image":
            return @"image/svg+xml";

        case @"org.webmproject.webp":
            return @"image/webp";

        default:
            return @"image/png";
    }
}

@end

var CPTextAttachmentContentsKey = @"CPTextAttachmentContents",
    CPTextAttachmentFileTypeKey = @"CPTextAttachmentFileType",
    CPTextAttachmentBoundsKey   = @"CPTextAttachmentBounds";

@implementation CPTextAttachment (CPCoding)

/*!
    Decodes the attachment. The image is made again from the archived data.
*/
- (id)initWithCoder:(CPCoder)aCoder
{
    var contentsString = [aCoder decodeObjectForKey:CPTextAttachmentContentsKey];

    self = [self initWithData:contentsString ? [CPData dataWithBase64:contentsString] : nil
                       ofType:[aCoder decodeObjectForKey:CPTextAttachmentFileTypeKey]];

    if (self && [aCoder containsValueForKey:CPTextAttachmentBoundsKey])
        _bounds = [aCoder decodeRectForKey:CPTextAttachmentBoundsKey];

    return self;
}

/*!
    Encodes the attachment's data, type and bounds. The view is not encoded.
*/
- (void)encodeWithCoder:(CPCoder)aCoder
{
    if (_contents)
        [aCoder encodeObject:[_contents base64] forKey:CPTextAttachmentContentsKey];

    if (_fileType)
        [aCoder encodeObject:_fileType forKey:CPTextAttachmentFileTypeKey];

    if (!CGRectIsEmpty(_bounds))
        [aCoder encodeRect:_bounds forKey:CPTextAttachmentBoundsKey];
}

@end
