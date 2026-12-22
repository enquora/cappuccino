/*
 * KitchenSinkSampleTree.j
 * ControlsKitchenSink
 *
 * Copyright (c) 2026 Daniel Böhringer, David Richardson
 *
 * Permission is hereby granted, free of charge, to any person obtaining a copy
 * of this software and associated documentation files (the "Software"), to deal
 * in the Software without restriction, including without limitation the rights
 * to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
 * copies of the Software, and to permit persons to whom the Software is
 * furnished to do so, subject to the following conditions:
 *
 * The above copyright notice and this permission notice shall be included in all
 * copies or substantial portions of the Software.
 *
 * THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
 * IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
 * FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
 * AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
 * LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
 * OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
 * SOFTWARE.
 */

/*
    The sample data of the Outline and Browser tabs: file-system trees. Each node is a
    dictionary with a "name" and an array of "children"; a node without children is a leaf.
    Each call returns a new tree, so the tabs share no state.

    KitchenSinkSampleTree is small: four levels below its root, so a browser shows several
    columns. KitchenSinkLargeSampleTree holds the 240 people of the People app as users, so a
    browser or outline view must scroll within a column and across columns.
*/

@import <Foundation/Foundation.j>

var KitchenSinkTreeNode = function(aName, children)
{
    return [CPDictionary dictionaryWithObjectsAndKeys:aName, @"name", children || [], @"children"];
};

/*
    Returns an array that holds the root node.
*/
function KitchenSinkSampleTree()
{
    var node = KitchenSinkTreeNode;

    return [
        node(@"Filesystem Root", [
            node(@"Applications", [
                node(@"Calculator"),
                node(@"Mail"),
                node(@"TextEdit")
            ]),
            node(@"Library", [
                node(@"Fonts", [
                    node(@"Courier.ttf"),
                    node(@"Helvetica.ttf")
                ]),
                node(@"Frameworks", [
                    node(@"AppKit.framework"),
                    node(@"Foundation.framework")
                ]),
                node(@"Read Me.txt")
            ]),
            node(@"Users", [
                node(@"Guest", [
                    node(@"Welcome.txt")
                ]),
                node(@"Admin", [
                    node(@"Documents", [
                        node(@"Notes.txt"),
                        node(@"Report.pdf")
                    ]),
                    node(@"Pictures", [
                        node(@"Holiday.jpg")
                    ])
                ])
            ])
        ])
    ];
}

/*
    Returns an array that holds the root node of the large tree. Its users are the people of
    the People integration app: the same Park-Miller generator, seed and lists as People's
    Library.j, drawn in the same order, so both apps show the same 240 people. The files in the
    users' folders come from a second generator with a seed of their own, so the tree is the
    same on every call.

    - Applications: about thirty applications.
    - Library: fonts, preferences, and application support folders.
    - Users: one folder for each of 240 people, named after the local part of the person's
      email address and sorted; each holds Desktop, Documents, Downloads and Pictures, with a
      few files in each. Documents also holds Work, with a folder for the person's People
      department, and Qualifications, with a folder for each of the person's People tags.

    The Users column holds 240 items, so it scrolls. A path down to a qualification's file
    (Users, person, Documents, Qualifications, tag, file) opens seven columns.
*/
/*
    A Park-Miller generator: a function that returns the next number in [0, 1) of the sequence
    that aSeed starts.
*/
var KitchenSinkRandomGenerator = function(aSeed)
{
    var seed = aSeed;

    return function()
    {
        seed = (seed * 16807) % 2147483647;
        return (seed - 1) / 2147483646;
    };
};

function KitchenSinkLargeSampleTree()
{
    var node = KitchenSinkTreeNode,
        random = KitchenSinkRandomGenerator(20261207);

    function pick(anArray, aRandom)
    {
        return anArray[Math.floor((aRandom || random)() * anArray.length)];
    }

    var firstNames = [@"Anna", @"Ben", @"Chloé", @"David", @"Elif", @"François", @"Greta", @"Hiro", @"Ingrid", @"José",
                      @"Karl", @"Lena", @"Mateo", @"Nina", @"Oskar", @"Paula", @"Quentin", @"Renée", @"Søren", @"Tomás",
                      @"Ute", @"Viktor", @"Wiebke", @"Xavier", @"Yuki", @"Zoë", @"Amélie", @"Björn", @"Clara", @"Dario"],
        lastNames = [@"Müller", @"Schmidt", @"Bauer", @"García", @"Dubois", @"Rossi", @"Nowak", @"Jensen", @"Tanaka", @"Smith",
                     @"Johnson", @"Öztürk", @"Novák", @"Silva", @"Fischer", @"Weber", @"Lefèvre", @"Kowalski", @"Andersson", @"Brown",
                     @"Costa", @"Hoffmann", @"Ivanova", @"Kim", @"Lambert", @"Martín", @"Nilsson", @"O'Brien", @"Peña", @"Wagner"];

    /*
        The local part of People's email address for a person.
    */
    function accountName(aFirst, aLast)
    {
        var raw = (aFirst + "." + aLast).toLowerCase();

        if (raw.normalize)
            raw = raw.normalize("NFD").replace(/[\u0300-\u036f]/g, "");

        return raw.replace(/ø/g, "o").replace(/[^a-z.]/g, "");
    }

    /*
        Between aMinimum and aMaximum files, each named from aNames with anExtension.
    */
    function files(aNames, aMinimum, aMaximum, anExtension)
    {
        var count = aMinimum + Math.floor(random() * (aMaximum - aMinimum + 1)),
            chosen = [];

        while (chosen.length < count && chosen.length < aNames.length)
        {
            var name = pick(aNames) + anExtension;

            if (chosen.indexOf(name) === -1)
                chosen.push(name);
        }

        return chosen.sort().map(function(aName) { return node(aName); });
    }

    var documentNames = [@"Budget", @"Meeting Notes", @"Proposal", @"Report", @"Contract", @"Invoice", @"Itinerary",
                         @"Presentation", @"Plan", @"Résumé", @"Letter", @"Checklist", @"Minutes", @"Forecast"],
        pictureNames = [@"Holiday", @"Family", @"Garden", @"Beach", @"Mountains", @"City", @"Birthday", @"Concert",
                        @"Snow", @"Harbour", @"Portrait", @"Sunset"],
        downloadNames = [@"Installer", @"Manual", @"Statement", @"Ticket", @"Archive", @"Receipt", @"Brochure"],
        desktopNames = [@"Notes", @"Screenshot", @"To Do", @"Draft"],
        users = [],
        accounts = {},
        people = KitchenSinkPeople(firstNames, lastNames, pick);

    /*
        The files of each department's Work folder, and of each tag's Qualifications folder.
    */
    var departmentFiles = {
            "Engineering":  [@"Architecture.pdf", @"Code Review Notes.txt", @"Release Plan.pdf"],
            "Design":       [@"Style Guide.pdf", @"Mockups.sketch", @"User Research.pdf"],
            "Marketing":    [@"Campaign Plan.pdf", @"Brand Guidelines.pdf", @"Launch Calendar.xlsx"],
            "Sales":        [@"Pipeline.xlsx", @"Quarterly Targets.pdf", @"Customer Visits.txt"],
            "Support":      [@"Escalation Guide.pdf", @"Known Issues.txt", @"Response Templates.docx"],
            "Finance":      [@"Budget.xlsx", @"Expense Policy.pdf", @"Year End Close.pdf"],
            "Legal":        [@"Contract Templates.docx", @"Compliance Checklist.pdf", @"Case Notes.txt"]
        },
        tagFiles = {
            "Remote":       [@"Remote Work Agreement.pdf", @"Home Office Checklist.pdf"],
            "Mentor":       [@"Mentoring Guide.pdf", @"Mentee Notes.txt"],
            "Onboarding":   [@"Onboarding Plan.pdf", @"Buddy Checklist.pdf"],
            "Speaker":      [@"Talk Slides.key", @"Speaker Bio.txt"],
            "Part-time":    [@"Schedule.pdf", @"Contract Addendum.pdf"],
            "Contractor":   [@"Statement of Work.pdf", @"Invoice Template.xlsx"],
            "First Aid":    [@"First Aid Certificate.pdf", @"Refresher Course.pdf"],
            "Volunteer":    [@"Volunteer Log.xlsx", @"Event Schedule.pdf"]
        };

    function leaves(aNames)
    {
        return aNames.map(function(aName) { return node(aName); });
    }

    for (var i = 0; i < people.length; i++)
    {
        var person = people[i],
            account = accountName(person.firstName, person.lastName),
            documents = files(documentNames, 3, 9, @".pdf");

        documents.push(node(@"Work", [node(person.department, leaves(departmentFiles[person.department]))]));

        if (person.tags.length)
            documents.push(node(@"Qualifications", person.tags.slice().sort().map(function(aTag)
            {
                return node(aTag, leaves(tagFiles[aTag]));
            })));

        /*
            The name lists are small, so two people can share a name. A number keeps each
            account name unique, as a system does.
        */
        if (accounts[account])
            account += ++accounts[account];
        else
            accounts[account] = 1;

        users.push(node(account, [
            node(@"Desktop", files(desktopNames, 0, 3, @".txt")),
            node(@"Documents", documents),
            node(@"Downloads", files(downloadNames, 1, 4, @".zip")),
            node(@"Pictures", files(pictureNames, 2, 8, @".jpg"))
        ]));
    }

    users.sort(function(lhs, rhs)
    {
        var a = [lhs objectForKey:@"name"],
            b = [rhs objectForKey:@"name"];

        return a < b ? -1 : (a > b ? 1 : 0);
    });

    var applications = [@"App Store", @"Automator", @"Books", @"Calculator", @"Calendar", @"Chess", @"Contacts",
                        @"Dictionary", @"FaceTime", @"Font Book", @"Freeform", @"Home", @"Image Capture", @"Keynote",
                        @"Mail", @"Maps", @"Messages", @"Music", @"News", @"Notes", @"Numbers", @"Pages", @"Photo Booth",
                        @"Photos", @"Podcasts", @"Preview", @"Reminders", @"Safari", @"Shortcuts", @"Stickies", @"Stocks",
                        @"TextEdit", @"Time Machine", @"Weather"],
        fonts = [@"Avenir", @"Baskerville", @"Courier", @"Didot", @"Futura", @"Georgia", @"Gill Sans", @"Helvetica",
                 @"Menlo", @"Optima", @"Palatino", @"Rockwell", @"Times", @"Verdana"],
        preferences = [@"com.example.calendar.plist", @"com.example.finder.plist", @"com.example.mail.plist",
                       @"com.example.safari.plist", @"com.example.textedit.plist"],
        support = [@"Address Book", @"CrashReporter", @"Dock", @"iCloud", @"Mail", @"Notes", @"Safari"];

    return [
        node(@"Filesystem Root", [
            node(@"Applications", applications.map(function(aName) { return node(aName + @".app"); })),
            node(@"Library", [
                node(@"Application Support", support.map(function(aName) { return node(aName, [node(@"Data.db"), node(@"Settings.plist")]); })),
                node(@"Fonts", fonts.map(function(aName) { return node(aName + @".ttc"); })),
                node(@"Preferences", preferences.map(function(aName) { return node(aName); }))
            ]),
            node(@"Users", users)
        ])
    ];
}

/*
    People's 240 sample people, in order: for each, an object with firstName, lastName,
    department and tags. People's Library.j draws, for each person, a first name, a last name, a
    department, a city, three numbers for the birth date, one for the salary, one for manager
    status, one for the number of tags, and then tags until it has that many different ones.
    Every draw advances the sequence, so this function makes the same draws from the same seed
    and the same lists, and keeps the values the tree uses. The department and tag lists are
    copies of LibraryDepartments and LibraryTags in People's Library.j, and must stay the same.
*/
function KitchenSinkPeople(firstNames, lastNames, pick)
{
    var random = KitchenSinkRandomGenerator(20101125),
        departments = [@"Engineering", @"Design", @"Marketing", @"Sales", @"Support", @"Finance", @"Legal"],
        tags = [@"Remote", @"Mentor", @"Onboarding", @"Speaker", @"Part-time", @"Contractor", @"First Aid", @"Volunteer"],
        people = [];

    for (var i = 0; i < 240; i++)
    {
        var firstName = pick(firstNames, random),
            lastName = pick(lastNames, random),
            department = pick(departments, random);

        // City, birth date (three draws), salary, manager status.
        for (var d = 0; d < 6; d++)
            random();

        var tagCount = Math.floor(random() * 3),
            personTags = [];

        while (personTags.length < tagCount)
        {
            var tag = pick(tags, random);

            if (personTags.indexOf(tag) === -1)
                personTags.push(tag);
        }

        people.push({ firstName: firstName, lastName: lastName, department: department, tags: personTags });
    }

    return people;
}
