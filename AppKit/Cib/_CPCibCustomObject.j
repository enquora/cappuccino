/*
 * _CPCibCustomObject.j
 * AppKit
 *
 * Created by Francisco Tolmasky.
 * Copyright 2008, 280 North, Inc.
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
@import <Foundation/CPObjJRuntime.j>

@class CPApplication


var _CPCibCustomObjectClassName = @"_CPCibCustomObjectClassName";

@implementation _CPCibCustomObject : CPObject
{
    CPString _className;
}

- (CPString)customClassName
{
    return _className;
}

- (void)setCustomClassName:(CPString)aClassName
{
    _className = aClassName;
}

- (CPString)description
{
    return [super description] + " (" + [self customClassName] + ')';
}

@end

@implementation _CPCibCustomObject (CPCoding)

- (id)initWithCoder:(CPCoder)aCoder
{
    self = [super init];

    if (self)
        _className = [aCoder decodeObjectForKey:_CPCibCustomObjectClassName];

    return self;
}

- (void)encodeWithCoder:(CPCoder)aCoder
{
    [aCoder encodeObject:_className forKey:_CPCibCustomObjectClassName];
}

- (id)_cibInstantiate
{
    var theClass = CPClassFromString(_className);

    // Hey this is us!
    if (theClass === [self class])
    {
        _className = @"CPObject";

        return self;
    }

    if (!theClass)
    {
        CPLog("Unknown class \"" + _className + "\" in cib file");
        theClass = [CPObject class];
    }

    if (theClass === [CPApplication class])
        return [CPApplication sharedApplication];

    /*
        2026-12-26: Problem: the items of a Font menu made in Interface Builder never showed the font of the
        selected text. Cause: the font manager in the nib was a new object, and text views report their font to
        the shared one. In canonical AppKit both are the same object. The class is looked up by its name because
        this file does not import CPFontManager.j.
    */
    if (theClass === CPClassFromString(@"CPFontManager"))
        return [theClass sharedFontManager];

    return [[theClass alloc] init];
}

@end
