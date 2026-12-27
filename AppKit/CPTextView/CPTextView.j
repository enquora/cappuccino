/*
 *  CPTextView.j
 *  AppKit
 *
 *  Created by Daniel Boehringer on 27/12/2013.
 *  All modifications copyright Daniel Boehringer 2013.
 *  Extensive code formatting and review by Andrew Hankinson
 *  Based on original work by
 *  Created by Emmanuel Maillard on 27/02/2010.
 *  Copyright Emmanuel Maillard 2010.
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

/*
    CPTextView is divided by responsibility. CPTextViewCore.j holds the class, its instance
    variables and the declaration of its delegate; each other file holds a category and imports
    CPTextViewCore.j. This file imports them all, so an import of CPTextView.j brings the
    complete class, with the class that takes its typing from the browser.
*/

@import "CPTextViewCore.j"
@import "CPTextView+Attachments.j"
@import "CPTextView+Bindings.j"
@import "CPTextView+Clipboard.j"
@import "CPTextView+Coding.j"
@import "CPTextView+Delegate.j"
@import "CPTextView+Dragging.j"
@import "CPTextView+Drawing.j"
@import "CPTextView+Editing.j"
@import "CPTextView+Formatting.j"
@import "CPTextView+Geometry.j"
@import "CPTextView+Lists.j"
@import "CPTextView+Movement.j"
@import "CPTextView+Ruler.j"
@import "CPTextView+Selection.j"
@import "CPTextView+Tracking.j"
@import "CPTextView+Undo.j"
@import "CPTextView+Validation.j"

@import "_CPNativeInputManager.j"
