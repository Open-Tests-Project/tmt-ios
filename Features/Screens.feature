@screens
Feature: Pictures of every screen
  Not a test of behaviour: walks through the app and keeps a picture of each
  screen, to look at after a change. The sheets here are the real ones: 13
  circles on a phone, 25 on an iPad. Run with: scripts/ci-test.sh tags screens

  Scenario: Every screen in English
    Given the app is launched in English
    Then I keep a picture named "01-start"
    When I open the info page
    Then I keep a picture named "02-info"
    When I go back
    And I open the settings
    And I turn on research mode
    Then I keep a picture named "03-settings"
    When I let the participant see the result
    And I choose to record the hand used
    And I close the settings
    Then I keep a picture named "04-start-research"
    When I start the test
    Then I keep a picture named "05-instructions"
    When I begin the sheet
    And I draw from circle 1 to circle 2
    And I draw from circle 2 to circle 3
    And I draw from circle 3 to circle 5
    Then I keep a picture named "06-practice-mistake"
    When I complete the sheet by drawing from circle 4
    And I begin the sheet
    And I draw from circle 1 to circle 2
    And I draw from circle 2 to circle 3
    Then I keep a picture named "07-part-a"
    When I complete the sheet by drawing from circle 4
    And I begin the sheet
    And I complete the sheet by drawing from circle 2
    And I begin the sheet
    And I draw from circle 1 to circle 2
    Then I keep a picture named "08-part-b"
    When I complete the sheet by drawing from circle 3
    Then I keep a picture named "09-result"

  Scenario: The countdown before a sheet
    Given the app runs short sessions in English with the countdown
    When I start the test
    And I begin the sheet without waiting for it
    Then I keep a picture named "10-countdown"
