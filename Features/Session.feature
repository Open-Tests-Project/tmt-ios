@smoke @session
Feature: Taking the test
  A participant reads the instructions of each sheet, connects the circles in
  order, and sees the time of each part at the end.

  Scenario: Connecting the circles by drawing a line
    Given the app runs short sessions in English
    When I start the test
    Then I see the text "Part A"
    And I see the text "Practice"
    And the instructions show an example of how to answer
    When I complete 1 sheet by drawing
    Then the instructions show no example
    When I complete every sheet by drawing
    Then the result page shows "Part A"
    And the result page shows "Part B"
    And the result page shows "Difference"
    And the result page shows "There are no norms for these times"
    When I close the results
    Then the start button says "Start"

  Scenario: Connecting the circles by touching them
    Given the app runs short sessions in English
    When I open the settings
    And I choose to answer by touching each circle
    And I close the settings
    And I start the test
    And I complete every sheet by touching
    Then the result page shows "Part A"
    And the result page shows 0 mistakes in every part

  Scenario: A wrong circle is a mistake, and the sheet goes on from the right one
    Given the app runs short sessions in English
    When I open the settings
    And I choose to answer by touching each circle
    And I close the settings
    And I start the test
    And I complete 1 sheet by touching
    And I begin the sheet
    And I touch circle 1
    And I touch circle 3
    And I complete the sheet by touching from circle 2
    And I complete every sheet by touching
    Then the result page shows 1 mistake in part "A"
    And the result page shows 0 mistakes in part "B"

  Scenario: A line that enters a wrong circle has to come back
    Given the app runs short sessions in English
    When I start the test
    And I begin the sheet
    And I draw from circle 1 to circle 3
    Then I am asked to go back to "1"
    When I draw from circle 1 to circle 2
    Then I am not asked to go back

  Scenario: A countdown comes before each sheet
    Given the app runs short sessions in English with the countdown
    When I open the settings
    Then the settings offer a countdown before each sheet, turned on
    When I close the settings
    And I start the test
    And I begin the sheet without waiting for it
    Then a countdown comes before the sheet
    When I complete the sheet by drawing from circle 2
    And I complete every sheet by drawing
    Then the result page shows "Part B"

  Scenario: A sheet ends when its time is up, and the test goes on
    Given the app runs short sessions in English with a time limit of 2 seconds
    When I start the test
    And I complete 1 sheet by drawing
    And I begin the sheet
    Then I am told that the time is up
    And I see the text "Part B"
    When I complete every sheet by drawing
    Then the result page shows "not completed"
    And the result page shows "Part B"

  Scenario: The test can be stopped
    Given the app runs short sessions in English
    When I start the test
    And I stop the test
    Then the start button says "Start"

  Scenario: The test in Italian
    Given the app runs short sessions in Italian
    When I start the test
    Then I see the text "Parte A"
    When I complete every sheet by drawing
    Then the result page shows "Parte B"
    And the result page shows "Per questi tempi non esistono norme"
