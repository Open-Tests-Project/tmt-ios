@smoke @forms
Feature: Two tests, by the size of the screen
  The test with 25 circles needs a screen about as large as a sheet of paper.
  On a phone its circles would be smaller than a fingertip, so a phone starts
  with the short form: 13 larger circles. They are two tests, with two names,
  and a researcher can choose either on any device.

  Scenario: The device starts with the test that suits its screen
    Given the app is launched in English
    Then the start screen names the test that suits this screen
    When I open the settings
    Then the settings have the test that suits this screen selected
    And I see the text "25 circles on each sheet"
    And I see the text "13 circles on each sheet"

  Scenario: A researcher chooses the other test and the choice is remembered
    Given the app is launched in English
    When I open the settings
    And I choose the test with 25 circles
    And I close the settings
    Then the start screen is titled "Trail Making Test"
    When I open the settings
    And I choose the short form
    And I close the settings
    Then the start screen is titled "Trail Making Test, short form"
    When I restart the app
    Then the start screen is titled "Trail Making Test, short form"

  Scenario: The sheets of the short form have 13 circles and those of the test 25
    Given the app is launched in English
    When I open the settings
    And I choose the short form
    And I choose to answer by touching each circle
    And I close the settings
    And I start the test
    And I begin the sheet
    Then the sheet has 6 circles
    When I complete the sheet by touching from circle 1
    And I begin the sheet
    Then the sheet has 13 circles
    When I stop the test
    And I close the results
    And I open the settings
    And I choose the test with 25 circles
    And I close the settings
    And I start the test
    And I begin the sheet
    Then the sheet has 8 circles
    When I complete the sheet by touching from circle 1
    And I begin the sheet
    Then the sheet has 25 circles

  Scenario: A saved session says which test it was and how large the circles were
    Given the app runs short sessions in English
    When I open the settings
    And I choose the short form
    And I turn on research mode
    And I close the settings
    And I enter the participant code "P-020"
    And I start the test
    And I complete every sheet by drawing
    And I close the results
    And I open the settings
    And I open the saved sessions
    And I open the saved session of "P-020"
    Then the saved session shows "Trail Making Test, short form"
    And the saved session shows "Circle on screen"
    And the saved session shows " mm"
