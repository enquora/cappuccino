/*
 *  _CPInputManagerStatechart.j
 *  AppKit
 *
 *  Created by David Richardson on 2026-12-29.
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

/*
    Imports the input manager's statechart in dependency order: each file takes
    names from the files above it.
*/

@import "_CPStatechart.js"
@import "_CPInputManagerStatechartCommon.js"
@import "_CPInputManagerStatechartKeys.js"
@import "_CPInputManagerStatechartClipboard.js"
@import "_CPInputManagerStatechartContext.js"
@import "_CPInputManagerStatechartComposition.js"
@import "_CPInputManagerStatechart.js"
