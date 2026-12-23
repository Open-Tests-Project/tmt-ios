@smoke
Feature: The start screen and the page about the test
  Whoever opens the app sees what the test is and can read what is different
  from the paper test, in the language of the device.

  Scenario: The start screen in English
    Given the app is launched in English
    Then the start screen names the test that suits this screen
    And the start button says "Start"
    And the start screen does not show research mode

  Scenario: The start screen in Italian
    Given the app is launched in Italian
    Then the start button says "Inizia"

  Scenario: The page about the test says what is different and shows the licence
    Given the app is launched in English
    When I open the info page
    Then the info page says "Every sheet is made anew"
    And the info page says "There are no norms for these times"
    When I open the licence
    Then I see an alert titled "MIT License"
    When I close the alert
    Then no alert is shown
