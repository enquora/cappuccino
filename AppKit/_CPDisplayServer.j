/*
 * _CPDisplayServer.j
 * AppKit
 *
 * Created by Francisco Tolmasky.
 * Copyright 2009, 280 North, Inc.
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

@import <Foundation/CPRunLoop.j>
@import "CPDOMDisplayServer.j"

PREPARE_DOM_OPTIMIZATION();

// The objects awaiting layout or display. A set preserves insertion order and excludes duplicates.
var displayObjects  = new Set(),
    layoutObjects   = new Set(),

    runLoop         = [CPRunLoop mainRunLoop];

function _CPDisplayServerAddDisplayObject(anObject)
{
    displayObjects.add(anObject);
}

function _CPDisplayServerAddLayoutObject(anObject)
{
    layoutObjects.add(anObject);
}

@implementation _CPDisplayServer : CPObject
{
}

/* @ignore
    Lays out and displays all pending objects. Each object is removed from its set before it is processed. It can
    therefore be added again during its own layout or display, and an object that raises an exception does not block
    the remaining ones in the next pass of the run loop.

    2026-12-28: Problem: an exception during the layout or drawing of a view ended all further display updates.
    Cause: this method rescheduled itself with the run loop only on normal completion.
*/
+ (void)run
{
    try
    {
        while (layoutObjects.size || displayObjects.size)
        {
            for (var object of layoutObjects)
            {
                layoutObjects.delete(object);
                [object layoutIfNeeded];
            }

            for (var object of displayObjects)
            {
                // Layout requested during display takes precedence over the remaining display work.
                if (layoutObjects.size)
                    break;

                displayObjects.delete(object);
                [object displayIfNeeded];
            }
        }
    }
    finally
    {
        [runLoop performSelector:@selector(run) target:self argument:nil order:0 modes:[CPDefaultRunLoopMode]];
    }
}

@end

[_CPDisplayServer run];
