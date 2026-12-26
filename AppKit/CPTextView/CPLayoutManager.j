/*
 *  CPLayoutManager.j
 *  AppKit
 *
 *  Created by Daniel Boehringer on 27/12/2013.
 *  All modifications copyright Daniel Boehringer 2013.
 *  Extensive code formatting and review by Andrew Hankinson
 *  Based on original work by
 *  Emmanuel Maillard on 27/02/2010.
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
    CPLayoutManager is divided by responsibility. CPLayoutManagerCore.j holds the class, its
    instance variables, its delegate and the text objects that it connects; each other file holds
    a category and imports CPLayoutManagerCore.j. This file imports them all, so an import of
    CPLayoutManager.j brings the complete class.
*/

@import "CPLayoutManagerCore.j"
@import "CPLayoutManager+Coding.j"
@import "CPLayoutManager+Drawing.j"
@import "CPLayoutManager+Layout.j"
@import "CPLayoutManager+LineFragments.j"
@import "CPLayoutManager+Points.j"
@import "CPLayoutManager+TemporaryAttributes.j"
