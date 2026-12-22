@import <AppKit/CPApplication.j>
@import <AppKit/CPKeyValueBinding.j>
@import <AppKit/CPMenu.j>
@import <AppKit/CPMenuItem.j>

var CPMenuValidatedUserInterfaceItemTestValidatedItems = [];

@class MenuTarget

@implementation CPMenuValidatedUserInterfaceItemTest : OJTestCase
{
    CPMenu                          _menu @accessors(property=menu);

    MenuTarget                      _menuTarget @accessors(property=menuTarget);
}

- (void)setUp
{
    // This will init the global var CPApp which are used internally in the AppKit
    [[CPApplication alloc] init];

    _menuTarget = [[MenuTarget alloc] init];
    [[CPApplication sharedApplication] setDelegate:_menuTarget];

    _menu = [[CPMenu alloc] init];

    [_menu addItem:[[CPMenuItem alloc] initWithTitle:@"implemented" action:@selector(implementedAction:) keyEquivalent:nil]];
    [_menu addItem:[[CPMenuItem alloc] initWithTitle:@"disabled" action:@selector(disabledAction:) keyEquivalent:nil]];
    [_menu addItem:[[CPMenuItem alloc] initWithTitle:@"unimplemented" action:@selector(unimplementedAction:) keyEquivalent:nil]];

    var parentItem = [[CPMenuItem alloc] initWithTitle:@"parent" action:nil keyEquivalent:nil];
    [_menu addItem:parentItem];

    [parentItem setSubmenu:[[CPMenu alloc] init]];
    [[parentItem submenu] addItem:[[CPMenuItem alloc] initWithTitle:@"Submenu 1" action:nil keyEquivalent:nil]];

    CPMenuValidatedUserInterfaceItemTestValidatedItems = [];

    // Update is what performs the autoenabling so we need to call it manually.
    // It's normally called automatically just before a menu becomes visible.
    [_menu update];
}

- (void)testAutoenable
{
    [self assertTrue:[[[self menu] itemWithTitle:@"implemented"] isEnabled] message:@"The implemented action should be enabled"];
    [self assertFalse:[[[self menu] itemWithTitle:@"disabled"] isEnabled] message:@"The disbabled action should be disabled"];
    [self assertFalse:[[[self menu] itemWithTitle:@"unimplemented"] isEnabled] message:@"The unimplemented action should be disabled"];
}

- (void)testThatParentMenusAreNotValidated
{
    var parentItem = [[self menu] itemWithTitle:@"parent"];

    [self assertTrue:[parentItem isEnabled] message:@"Parent items should never be disabled"];
    [self assertFalse:[[[self menuTarget] validatedItems] containsObject:parentItem] message:@"Parent items should never be validated"];
}

/*
    No object can answer an item without an action, so the item cannot be chosen.
*/
- (void)testAnItemWithoutAnActionIsDisabled
{
    var heading = [_menu addItemWithTitle:@"Heading" action:nil keyEquivalent:@""];

    [_menu update];

    [self assertFalse:[heading isEnabled]];
}

- (void)testAnItemWithATargetButNoActionIsDisabled
{
    var item = [_menu addItemWithTitle:@"Target only" action:nil keyEquivalent:@""];

    [item setTarget:_menuTarget];
    [_menu update];

    [self assertFalse:[item isEnabled]];
}

- (void)testAnItemIsEnabledOnceItHasAnAction
{
    var item = [_menu addItemWithTitle:@"Later" action:nil keyEquivalent:@""];

    [_menu update];
    [item setAction:@selector(implementedAction:)];
    [_menu update];

    [self assertTrue:[item isEnabled]];
}

- (void)testASeparatorIsDisabled
{
    var separator = [CPMenuItem separatorItem];

    [_menu addItem:separator];
    [_menu update];

    [self assertFalse:[separator isEnabled]];
}

/*
    A menu that does not enable its items leaves them all as they were set.
*/
- (void)testAMenuThatDoesNotEnableItsItemsLeavesAnItemWithoutAnActionEnabled
{
    var item = [_menu addItemWithTitle:@"Heading" action:nil keyEquivalent:@""];

    [_menu setAutoenablesItems:NO];
    [_menu update];

    [self assertTrue:[item isEnabled]];
}

/*
    A target binding names the method in its options, so its item has no action.
*/
- (void)testAnItemWithATargetBindingIsEnabledIfTheBoundTargetHasTheMethod
{
    var known = [_menu addItemWithTitle:@"Known" action:nil keyEquivalent:@""],
        unknown = [_menu addItemWithTitle:@"Unknown" action:nil keyEquivalent:@""],
        model = [CPDictionary dictionaryWithObject:_menuTarget forKey:@"receiver"];

    [known bind:CPTargetBinding
       toObject:model
    withKeyPath:@"receiver"
        options:[CPDictionary dictionaryWithObject:@"implementedAction:" forKey:CPSelectorNameBindingOption]];

    [unknown bind:CPTargetBinding
         toObject:model
      withKeyPath:@"receiver"
          options:[CPDictionary dictionaryWithObject:@"unimplementedAction:" forKey:CPSelectorNameBindingOption]];

    [_menu update];

    [self assertTrue:[known isEnabled] message:@"the bound target has the method"];
    [self assertFalse:[unknown isEnabled] message:@"the bound target has not the method"];
}

/*
    An item whose enabled state is bound follows its binding. The items after it are updated as
    in any menu.
*/
- (void)testItemsAfterAnItemWithABoundEnabledStateAreUpdated
{
    var menu = [[CPMenu alloc] init],
        model = [CPDictionary dictionaryWithObject:YES forKey:@"allowed"],
        bound = [menu addItemWithTitle:@"Bound" action:@selector(implementedAction:) keyEquivalent:@""],
        implemented = [menu addItemWithTitle:@"Implemented" action:@selector(implementedAction:) keyEquivalent:@""],
        disabled = [menu addItemWithTitle:@"Disabled" action:@selector(disabledAction:) keyEquivalent:@""],
        unimplemented = [menu addItemWithTitle:@"Unimplemented" action:@selector(unimplementedAction:) keyEquivalent:@""],
        heading = [menu addItemWithTitle:@"Heading" action:nil keyEquivalent:@""];

    [bound bind:CPEnabledBinding toObject:model withKeyPath:@"allowed" options:nil];
    [implemented setEnabled:NO];

    [menu update];

    [self assertTrue:[bound isEnabled] message:@"the bound value is YES"];
    [self assertTrue:[implemented isEnabled] message:@"the target has the method"];
    [self assertFalse:[disabled isEnabled] message:@"the target refuses the item"];
    [self assertFalse:[unimplemented isEnabled] message:@"no object has the method"];
    [self assertFalse:[heading isEnabled] message:@"no action"];
}

- (void)testEachItemWithABoundEnabledStateFollowsItsOwnBinding
{
    var menu = [[CPMenu alloc] init],
        model = [CPDictionary dictionaryWithObjects:[YES, NO] forKeys:[@"allowed", @"forbidden"]],
        first = [menu addItemWithTitle:@"First" action:@selector(implementedAction:) keyEquivalent:@""],
        second = [menu addItemWithTitle:@"Second" action:@selector(implementedAction:) keyEquivalent:@""],
        third = [menu addItemWithTitle:@"Third" action:@selector(implementedAction:) keyEquivalent:@""];

    [first bind:CPEnabledBinding toObject:model withKeyPath:@"allowed" options:nil];
    [second bind:CPEnabledBinding toObject:model withKeyPath:@"forbidden" options:nil];
    [third bind:CPEnabledBinding toObject:model withKeyPath:@"allowed" options:nil];

    // Set each item against its binding, so that only the update can correct it.
    [first setEnabled:NO];
    [second setEnabled:YES];
    [third setEnabled:NO];

    [menu update];

    [self assertTrue:[first isEnabled] message:@"the first item"];
    [self assertFalse:[second isEnabled] message:@"the second item"];
    [self assertTrue:[third isEnabled] message:@"the third item"];
}

@end

@implementation MenuTarget : CPObject
{
    CPArray                     _validatedItems @accessors(property=validatedItems, readonly);
}

- (id)init
{
    if (self = [super init])
    {
        _validatedItems = [];
    }

    return self;
}

- (BOOL)validateMenuItem:(CPMenuItem)theMenuItem
{
    [_validatedItems addObject:theMenuItem];

    if ([theMenuItem action] === @selector(disabledAction:))
        return NO;

    return YES;
}

- (@action)implementedAction:(id)theSender
{

}

- (@action)disabledAction:(id)theSender
{

}

@end
