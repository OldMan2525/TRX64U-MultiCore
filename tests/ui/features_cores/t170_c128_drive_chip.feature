# core: c128
Feature: F1 Home names the drive the emulation runs (T170 D9): the type as a chip beside the machine, empty, with a disk in and with the longest real file name (emulator pictures for the UX look, nothing asserted on pixels)

  Scenario: Home with the empty drive
    Given the menu is open
    Then I save the picture "t170-c128-home-empty"

  Scenario: Home with a disk mounted
    When I move to "Drive A:"
    And I press RETURN
    And I move to "Mount from Library..."
    And I press RETURN
    When I open the medium "USB0"
    And I move to the file "games"
    And I press RETURN
    And I move to the file "alpha.d64"
    And I press RETURN
    Given the menu is open on F1
    Then I save the picture "t170-c128-home-mounted"

  Scenario: Home with the longest file name mounted
    When I move to "Drive A:"
    And I press RETURN
    And I move to "Replace from Library..."
    And I press RETURN
    When I open the medium "USB0"
    And I move to the file "games"
    And I press RETURN
    And I move to the file "Turrican_II_The_Final_Fight_Director_Cut_Disk_1_of_3_Fixed.d64"
    And I press RETURN
    Given the menu is open on F1
    Then I save the picture "t170-c128-home-long-name"
