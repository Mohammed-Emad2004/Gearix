using System;
using System.Collections.Generic;
using System.ComponentModel.DataAnnotations;
using System.Linq;
using System.Text;
using System.Threading.Tasks;

namespace Shopify.Application.DTO.Auth
{
    public class LoginDTO
    {
        [Required]
        [EmailAddress]
        [RegularExpression(
    @"^[A-Za-z0-9._%+-]+@(gmail\.com|yahoo\.com|example\.test)$",
    ErrorMessage = "Email must use an authorized domain.")]
        public string Email { get; set; } = string.Empty;

        [Required]
        public string Password { get; set; } = string.Empty;
    }
}
