@store
Feature: Pictures for the App Store
  Not a test of behaviour: walks through a real session and keeps the pictures
  of the App Store page, numbered in the order they are uploaded. Run with:
  scripts/store-screenshots.sh

  Scenario Outline: The App Store pictures in <language>
    Given the app is launched in <language>
    Then I keep a picture named "<code>-5-start"
    When I open the settings
    And I turn on research mode
    And I let the participant see the result
    Then I keep a picture named "<code>-6-research"
    When I close the settings
    And I enter the participant code "P-001"
    And I start the test
    Then I keep a picture named "<code>-3-instructions"
    When I begin the sheet
    And I complete the sheet by drawing from circle 1
    And I begin the sheet
    And I draw from circle 1 to circle 2
    And I draw from circle 2 to circle 3
    And I draw from circle 3 to circle 4
    And I draw from circle 4 to circle 5
    And I draw from circle 5 to circle 6
    Then I keep a picture named "<code>-1-part-a"
    When I complete the sheet by drawing from circle 7
    And I begin the sheet
    And I complete the sheet by drawing from circle 1
    And I begin the sheet
    And I draw from circle 1 to circle 2
    And I draw from circle 2 to circle 3
    And I draw from circle 3 to circle 4
    And I draw from circle 4 to circle 5
    And I draw from circle 5 to circle 6
    Then I keep a picture named "<code>-2-part-b"
    When I complete the sheet by drawing from circle 7
    Then I keep a picture named "<code>-4-result"
    When I close the results
    And I open the settings
    And I open the saved sessions
    And I open the saved session of "P-001"
    Then I keep a picture named "<code>-7-saved-session"
    When I go back
    And I open the page of the export
    Then I keep a picture named "<code>-8-export"

    Examples:
      | language | code |
      | English  | en   |
      | Italian  | it   |
