@smoke @research
Feature: Research mode
  A researcher turns on research mode to save every session on the device,
  with a participant code, and exports the sessions as files.

  Scenario: Research mode is off until a researcher turns it on
    Given the app is launched in English
    When I open the settings
    Then I do not see the text "Saved sessions"
    When I turn on research mode
    Then I see the text "Show the result to the participant"
    And the settings offer the same sheets for everyone
    When I open the saved sessions
    Then I see the text "No saved sessions"
    When I go back
    And I close the settings
    Then the start screen shows research mode

  Scenario: A session is saved, the result stays hidden and the data can be exported
    Given the app runs short sessions in English
    When I open the settings
    And I turn on research mode
    And I close the settings
    And I enter the participant code "P-017"
    And I start the test
    And I complete every sheet by drawing
    Then I see the thank-you instead of the result
    When I close the results
    And I open the settings
    And I open the saved sessions
    Then a session of "P-017" is saved
    When I open the saved session of "P-017"
    Then the saved session shows "Drawing a line"
    And the saved session shows "P-017"
    When I go back
    And I export the saved sessions
    Then the share sheet offers the exported files

  Scenario: The researcher records the hand the participant uses
    Given the app runs short sessions in English
    When I open the settings
    And I turn on research mode
    And I choose to record the hand used
    And I close the settings
    And I enter the participant code "P-019"
    And I answer "Left" for the hand used
    And I answer "Right" for the writing hand
    And I start the test
    And I complete every sheet by drawing
    And I close the results
    Then no hand is chosen on the start screen
    When I open the settings
    And I open the saved sessions
    And I open the saved session of "P-019"
    Then the saved session shows "Hand used"
    And the saved session shows "Left"
    And the saved session shows "Writing hand"

  Scenario: The researcher labels the time point of the sessions
    Given the app runs short sessions in English
    When I open the settings
    And I turn on research mode
    And I close the settings
    Then the start screen shows no time point
    When I open the settings
    And I set the time point to "before"
    And I close the settings
    Then the start screen shows the time point "before"
    When I enter the participant code "P-023"
    And I start the test
    And I complete every sheet by drawing
    And I close the results
    And I open the settings
    And I open the saved sessions
    And I open the saved session of "P-023"
    Then the saved session shows "Time point"
    And the saved session shows "before"

  Scenario: A sheet that was interrupted says so in the saved session
    Given the app runs short sessions in English
    When I open the settings
    And I turn on research mode
    And I close the settings
    And I enter the participant code "P-021"
    And I start the test
    And I begin the sheet
    And I ask to stop the test and then go on
    And I complete the sheet by drawing from circle 1
    And I complete every sheet by drawing
    And I close the results
    And I open the settings
    And I open the saved sessions
    And I open the saved session of "P-021"
    Then the saved session shows "Interruptions: 1"
    When I go back
    And I delete all the saved sessions
    Then I see the text "No saved sessions"

  Scenario: A stopped session is saved as far as it went
    Given the app runs short sessions in English
    When I open the settings
    And I turn on research mode
    And I close the settings
    And I enter the participant code "P-018"
    And I start the test
    And I complete 2 sheets by drawing
    And I stop the test
    And I close the results
    And I open the settings
    And I open the saved sessions
    Then a session of "P-018" is saved
    When I delete all the saved sessions
    Then I see the text "No saved sessions"

  Scenario: The settings are remembered
    Given the app is launched in English
    When I open the settings
    And I turn on research mode
    And I close the settings
    And I restart the app
    Then the start screen shows research mode

  Scenario: The settings speak the device language
    Given the app is launched in Italian
    When I open the settings
    Then the settings show "Modalità ricerca"
    When I turn on research mode
    Then I see the text "Mostra il risultato al partecipante"
