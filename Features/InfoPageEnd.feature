@smoke
Feature: The end of the page about the test
  Every app of the project ends this page the same way: where the code is,
  where to report a problem, an address to write to, whose app it is and the
  version. The sentences name this app's own repository.

  Scenario Outline: The page about the test says whose app this is
    Given the app is launched in <language>
    When I open the info page
    Then the info page says "<contact>"
    And the info page ends with the line "<line>" above the app's version

    Examples:
      | language | contact                                                 | line                           |
      | English  | If you do not use GitHub, write to zsimolabs@gmail.com. | Part of the Open Tests Project |
      | Italian  | Se non usi GitHub, scrivi a zsimolabs@gmail.com.        | Parte dell'Open Tests Project  |
