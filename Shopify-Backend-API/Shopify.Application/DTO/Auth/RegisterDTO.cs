using System;
using System.Collections.Generic;
using System.ComponentModel.DataAnnotations;
using System.Linq;
using System.Text;
using System.Threading.Tasks;

namespace Shopify.Application.DTO.Auth
{
    public class RegisterDTO
    {
        [Required]
        public string FirstName { get; set; } = string.Empty;
        [Required]
        public string LastName { get; set; } = string.Empty;
        [Required]
        [EmailAddress]
        [RegularExpression(
        @"^[A-Za-z0-9._%+-]+@(gmail\.com|yahoo\.com)$",
        ErrorMessage = "Email must use a Gmail or Yahoo address.")]
        public string Email { get; set; } = string.Empty;
        [Required]
        
        public string Password { get; set; } = string.Empty;
        [Required] 
        [Compare(nameof(Password))]
        public string ConfirmPassword { get; set; } = string.Empty;

        [RegularExpression(@"^(010|011|012|015)\d{8}$",
        ErrorMessage = "Phone number must be a valid Egyptian mobile number.")]
        
        public string PhoneNumber { get; set; } = string.Empty;



    }
}
