/*
 * CPKeyBinding.j
 * AppKit
 *
 * Created by Nicholas Small.
 * Copyright 2010, 280 North, Inc.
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
@import <Foundation/CPArray.j>

@import "CPEvent_Constants.j"
@import "CPText.j"
@import "_CPKeyboard.j"

/*
    Key bindings for the host operating system of the browser. _CPKeyboard.j
    defines the key bindings of each operating system.
*/
CPStandardKeyBindings = _CPCurrentKeyboard().keyBindings;

var CPKeyBindingCache = {};

@implementation CPKeyBinding : CPObject
{
    CPString    _key;
    unsigned    _modifierFlags;

    CPArray     _selectors;

    CPString    _cacheName;     // Normalized names of the preceding keystrokes and of the key.
    CPString    _chordPrefix;   // Normalized names up to and including the key if keystrokes follow; otherwise nil.
}

+ (void)initialize
{
    if (self !== [CPKeyBinding class])
        return;

    [self createKeyBindingsFromJSObject:CPStandardKeyBindings];
}

/*!
    Adds the key bindings defined in a plain object. Each property maps a key to a selector, to an array of
    selectors, or, for a multi-stroke key binding, to a plain object with the key bindings of the next keystroke:
    \c {"^x": {"^s": "save:"}}.
    @param anObject the key bindings
*/
+ (void)createKeyBindingsFromJSObject:(JSObject)anObject
{
    [self _createKeyBindingsFromJSObject:anObject chordPrefix:@""];
}

+ (void)_createKeyBindingsFromJSObject:(JSObject)anObject chordPrefix:(CPString)aPrefix
{
    for (var key in anObject)
    {
        var value = anObject[key],
            hasNextKeystroke = value && typeof value === "object" && !value.isa,
            binding = [[CPKeyBinding alloc] initWithPhysicalKeyString:key selectors:hasNextKeystroke ? [] : value];

        binding._cacheName = aPrefix + binding._cacheName;

        if (hasNextKeystroke)
        {
            binding._chordPrefix = binding._cacheName + @" ";
            [self _createKeyBindingsFromJSObject:value chordPrefix:binding._chordPrefix];
        }

        [self cacheKeyBinding:binding];
    }
}

/* @ignore
    Replaces all key bindings with those defined in anObject. Tests use this
    method to select the key bindings of an operating system.
*/
+ (void)_replaceKeyBindingsWithJSObject:(JSObject)anObject
{
    CPKeyBindingCache = {};
    [self createKeyBindingsFromJSObject:anObject];
}

+ (void)cacheKeyBinding:(CPKeyBinding)aBinding
{
    if (!aBinding)
        return;

    CPKeyBindingCache[[aBinding _cacheName]] = aBinding;
}

+ (CPKeyBinding)keyBindingForKey:(CPString)aKey modifierFlags:(unsigned)aFlag
{
    return [self _keyBindingForKey:aKey modifierFlags:aFlag chordPrefix:nil];
}

/* @ignore
    Returns the key binding of a keystroke that continues the chord with the given prefix; otherwise, the key binding
    of the keystroke by itself, or nil.
*/
+ (CPKeyBinding)_keyBindingForKey:(CPString)aKey modifierFlags:(unsigned)aFlag chordPrefix:(CPString)aPrefix
{
    var cacheName = [[[self alloc] initWithKey:aKey modifierFlags:aFlag selectors:nil] _cacheName];

    return (aPrefix && CPKeyBindingCache[aPrefix + cacheName]) || CPKeyBindingCache[cacheName] || nil;
}

+ (CPArray)selectorsForKey:(CPString)aKey modifierFlags:(unsigned)aFlag
{
    return [[self keyBindingForKey:aKey modifierFlags:aFlag] selectors];
}

- (id)initWithPhysicalKeyString:(CPString)binding selectors:(CPArray)selectors
{
    var components = binding.split(@""),
        modifierFlags = ([components containsObject:@"$"] ? CPShiftKeyMask : 0) |
                        ([components containsObject:@"^"] ? CPControlKeyMask : 0) |
                        ([components containsObject:@"~"] ? CPAlternateKeyMask : 0) |
                        ([components containsObject:@"@"] ? CPCommandKeyMask : 0);

    if (![selectors isKindOfClass:CPArray])
        selectors = [selectors];

    return [self initWithKey:[components lastObject] modifierFlags:modifierFlags selectors:selectors];
}

- (id)initWithKey:(CPString)aKey modifierFlags:(unsigned)aFlag selectors:(CPArray)selectors
{
    self = [super init];

    if (self)
    {
        _key = aKey;
        _modifierFlags = aFlag;

        _selectors = selectors;

        // We normalize our key binding string in order to properly cache it.
        // We want to ensure the modifiers are always in the same order.
        var cacheName = [];

        if (_modifierFlags & CPCommandKeyMask)
            cacheName.push(@"@");
        if (_modifierFlags & CPControlKeyMask)
            cacheName.push(@"^");
        if (_modifierFlags & CPAlternateKeyMask)
            cacheName.push(@"~");
        if (_modifierFlags & CPShiftKeyMask)
            cacheName.push(@"$");

        cacheName.push(_key);

        _cacheName = cacheName.join(@"");
    }

    return self;
}

- (CPString)key
{
    return _key;
}

- (unsigned)modifierFlags
{
    return _modifierFlags;
}

- (CPArray)selectors
{
    return _selectors;
}

- (CPString)_cacheName
{
    return _cacheName;
}

- (CPString)_chordPrefix
{
    return _chordPrefix;
}

- (BOOL)isEqual:(CPKeyBinding)rhs
{
    return _key === [rhs key] && _modifierFlags === [rhs modifierFlags] && _cacheName === [rhs _cacheName];
}

- (CPString)description
{
    return [CPString stringWithFormat:@"<KeyBinding string: '%@' modifierFlags: 0x%lx selectors: %@>", _key, _modifierFlags, _selectors];
}

@end
