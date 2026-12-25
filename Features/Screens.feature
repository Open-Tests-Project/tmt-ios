@screens
Feature: Pictures of every screen
  Not a test of behaviour: walks through the app and keeps a picture of each
  screen, to look at after a change. The sheets here are the real ones: 13
  circles on a phone, 25 on an iPad. Run with: scripts/ci-test.sh tags screens
  With PICTURES_DIR set to a folder, each picture is also written there, with
  a text file of what the screen offers to VoiceOver.

  Scenario: Every screen in English
    Given the app is launched in English
    Then I keep a picture named "01-start"
    When I open the info page
    Then I keep a picture named "02-info"
    When I scroll to the end of the info page
    Then I keep a picture named "02-info-end"
    When I go back
    And I open the settings
    And I turn on research mode
    Then I keep a picture named "03-settings"
    When I let the participant see the result
    And I choose to record the hand used
    And I close the settings
    Then I keep a picture named "04-start-research"
    When I enter the participant code "P-001"
    And I start the test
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
    When I close the results
    And I open the settings
    And I open the saved sessions
    Then I keep a picture named "11-saved-sessions"
    When I open the saved session of "P-001"
    Then I keep a picture named "12-saved-session"
    When I go back
    And I open the page of the export
    Then I keep a picture named "14-export"
    When I choose only some days
    Then I keep a picture named "15-export-days"

  Scenario: The countdown before a sheet
    Given the app runs short sessions in English with the countdown
    When I start the test
    And I begin the sheet without waiting for it
    Then I keep a picture named "10-countdown"

  Scenario: The question about stopping
    Given the app runs short sessions in English
    When I start the test
    And I begin the sheet
    And I ask to stop the test
    Then I keep a picture named "13-stop-question"
