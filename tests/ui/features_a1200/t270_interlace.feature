# core: amiga1200
Feature: T270 D12 ux-review: the F5 tabs and the Video tab with the Interlace row (emulator pictures, nothing asserted on pixels)

  Scenario: the tab bar, the core tab, the Video tab, each Interlace value, the neighbour
    Given the menu is open on F5
    Then I save the picture "a1200-f5-core"
    When I press 2
    Then I save the picture "a1200-f5-video"
    When I move to "Interlace"
    Then I save the picture "a1200-f5-interlace-sel"
    When I set "Interlace" to "Weave"
    Then I save the picture "a1200-f5-interlace-weave"
    When I set "Interlace" to "Off"
    Then I save the picture "a1200-f5-interlace-off"
    When I set "Interlace" to "Weave + motion fix"
    Then I save the picture "a1200-f5-interlace-mfix"
    When I press 3
    Then I save the picture "a1200-f5-audio"
    When I press 4
    Then I save the picture "a1200-f5-input"
