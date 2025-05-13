% https://www.mathworks.com/help/simulink/ug/adding-libraries-to-the-library-browser.html

function blkStruct = slblocks
% This function specifies that the library 'mylib'
% should appear in the Library Browser with the 
% name 'My Library'

    Browser.Library = 'analog_soft_cells';
    % 'mylib' is the name of the library

    Browser.Name = 'Analog Soft Cells';
    % 'My Library' is the library name that appears
    % in the Library Browser

    blkStruct.Browser = Browser;